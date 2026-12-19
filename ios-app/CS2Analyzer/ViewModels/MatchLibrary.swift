import Foundation
import Observation

/// Список матчей: подложенные вручную в `Resources/SampleMatches` (этап I2) плюс разобранные
/// на устройстве и закэшированные в `MatchStore` (этап I9). Источник скрыт за этим классом —
/// остальной код про `MatchStore`/подложенные файлы ничего не знает, только про `items` и
/// `match(for:)`.
///
/// The initializer reads nothing: the samples take seconds to decode on an old iPad, so `load()` does it in
/// the background while the interface shows a loading indicator.
@Observable
final class MatchLibrary {
    private(set) var items: [MatchSummary] = []
    /// Ошибки загрузки отдельных подложенных матчей (не должны случаться при обычной
    /// сборке — список фиксирован, — но сбой одного файла не должен прятать остальные).
    private(set) var loadErrors: [String] = []
    /// `true` from the start until `load()` has finished.
    private(set) var isLoading = true

    private var samples = Samples()
    /// Cached matches opened since the list was last refreshed.
    private var openedMatches: [String: MatchModel] = [:]
    private let store: MatchStore
    private let settings: AppSettings

    private struct Samples {
        var items: [MatchSummary] = []
        var errors: [String] = []
        var matches: [String: MatchModel] = [:]
    }

    private struct Entry {
        let id: String
        let resource: String
    }

    private static let manifest: [Entry] = [
        Entry(id: "sample-mirage", resource: "sample_mirage"),
        Entry(id: "sample-ancient", resource: "sample_ancient"),
    ]

    init(store: MatchStore = MatchStore(), settings: AppSettings = AppSettings()) {
        self.store = store
        self.settings = settings
    }

    /// Loads the list in the background. Called once at launch; a demo imported meanwhile is not lost, the
    /// cache is read again at the end.
    @MainActor
    func load() async {
        guard isLoading else { return }
        samples = await Task.detached(priority: .userInitiated) { Self.loadSamples() }.value
        loadErrors = samples.errors
        isLoading = false
        refreshCached()
    }

    /// Суммарный размер кэша в байтах, для экрана настроек.
    var cacheSizeBytes: Int { store.totalSizeBytes }

    /// Удаляет закэшированный матч вручную (этап I6) — не действует на подложенные вручную
    /// образцы (`sample-mirage`/`sample-ancient`): их в `store` просто нет.
    func deleteCached(id: String) {
        store.delete(id: id)
        refreshCached()
    }

    /// Подгоняет кэш под текущий лимит настроек прямо сейчас — после смены лимита в
    /// `SettingsView`, не дожидаясь следующего импорта.
    func enforceCacheLimit() {
        store.enforceSizeLimit(maxBytes: settings.maxCacheBytes)
        refreshCached()
    }

    /// The whole match, read from the cache in the background if it is not in memory yet.
    @MainActor
    func match(for id: String) async throws -> MatchModel {
        if let match = samples.matches[id] ?? openedMatches[id] { return match }
        let store = store
        let match = try await Task.detached(priority: .userInitiated) {
            let match = try store.loadMatch(for: id)
            store.touch(id: id)
            return match
        }.value
        openedMatches[id] = match
        return match
    }

    /// Reads the list of cached matches again; the samples stay in memory and are not decoded twice.
    private func refreshCached() {
        openedMatches = [:]
        items = samples.items + store.listMeta().map(\.summary)
    }

    private static func loadSamples() -> Samples {
        var samples = Samples()
        for entry in manifest {
            do {
                let match = try loadMatch(resource: entry.resource)
                samples.matches[entry.id] = match
                let score = match.score
                samples.items.append(
                    MatchSummary(
                        id: entry.id,
                        map: match.map,
                        scoreT: score.t,
                        scoreCT: score.ct,
                        roundsCount: match.rounds.count,
                        playersCount: match.players.count
                    )
                )
            } catch {
                samples.errors.append("\(entry.resource): \(error.localizedDescription)")
            }
        }
        return samples
    }

    private static func loadMatch(resource: String) throws -> MatchModel {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json.gz") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let gzipped = try Data(contentsOf: url)
        let json = try gzipped.gunzipped()
        return try MatchModel.decode(from: json)
    }

    /// Разбирает выбранную демку на устройстве (этап I9) и добавляет результат в список.
    /// Хэширует файл первым делом: если демка уже разобрана и версия формата не устарела,
    /// повторный разбор пропускается (`ipad-doc.md` разд. 9). `onProgress` зовётся с фонового
    /// потока — вызывающая сторона сама решает, как и когда переключиться на главный.
    ///
    /// `cancellation` (этап N4): отмена прерывает хеширование и разбор, а также не даёт записать
    /// уже готовый результат в кэш — после отмены в `MatchStore` и в списке ничего не появляется,
    /// временный файл удаляется; бросает `LocalParserError.cancelled`.
    @discardableResult
    func importDemo(
        at url: URL,
        cancellation: ParseCancellation = ParseCancellation(),
        onProgress: @escaping (ParseProgress) -> Void
    ) async throws -> MatchSummary {
        let store = self.store
        let maxCacheBytes = settings.maxCacheBytes
        let meta = try await Task.detached(priority: .userInitiated) {
            try withDemoFileAccess(url) { localURL -> CachedMatchMeta in
                let id = try DemoHasher.sha256Hex(ofFileAt: localURL, cancellation: cancellation)
                if let cached = store.meta(for: id), cached.schemaVersion == supportedSchemaVersion {
                    store.touch(id: id)
                    return cached
                }

                let tmpOut = FileManager.default.temporaryDirectory
                    .appendingPathComponent("import-\(UUID().uuidString).json.gz")
                defer { try? FileManager.default.removeItem(at: tmpOut) }
                try LocalParser.parse(
                    demoPath: localURL.path, outPath: tmpOut.path, cancellation: cancellation, onProgress: onProgress
                )

                let gzipped = try Data(contentsOf: tmpOut)
                let json = try gzipped.gunzipped()
                let match = try MatchModel.decode(from: json)
                try cancellation.throwIfCancelled()
                let meta = CachedMatchMeta(
                    id: id, map: match.map, scoreT: match.score.t, scoreCT: match.score.ct,
                    roundsCount: match.rounds.count, playersCount: match.players.count,
                    schemaVersion: match.schemaVersion, parsedAt: Date(), lastOpenedAt: Date(),
                    sizeBytes: gzipped.count
                )
                try store.store(id: id, gzippedJSON: gzipped, meta: meta)
                store.enforceSizeLimit(maxBytes: maxCacheBytes)
                return meta
            }
        }.value

        await MainActor.run { refreshCached() }
        return meta.summary
    }
}
