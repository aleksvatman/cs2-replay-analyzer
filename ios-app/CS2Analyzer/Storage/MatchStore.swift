import Foundation

/// Metadata of a cached match (`meta.json`): the little the list needs
/// without unpacking and decoding the whole JSON.
struct CachedMatchMeta: Codable {
    let id: String
    let map: String
    let scoreT: Int
    let scoreCT: Int
    let roundsCount: Int
    let playersCount: Int
    let schemaVersion: Int
    let parsedAt: Date
    var lastOpenedAt: Date
    let sizeBytes: Int

    var summary: MatchSummary {
        MatchSummary(
            id: id, map: map, scoreT: scoreT, scoreCT: scoreCT,
            roundsCount: roundsCount, playersCount: playersCount
        )
    }
}

/// Local cache of parsed matches (`docs/ipad-doc.md` sec. 9): `Application Support/matches/<id>/
/// {match.json.gz, meta.json}`, `id` is the SHA-256 of the source demo, so that the same file is not
/// parsed twice. The JSON is stored compressed: saving space matters more than the unpacking time
/// (measured in I1, `docs/summary.md`). The size limit (`enforceSizeLimit`) and
/// manual deletion (`delete`) are stage I6, called by `SettingsView`/`MatchLibrary`.
final class MatchStore {
    private let root: URL
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    /// `rootDirectory` overrides the cache directory, for tests: they must not share state
    /// with the app's real cache or with other tests. `Application Support` by default.
    init(rootDirectory: URL? = nil) {
        if let rootDirectory {
            root = rootDirectory
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            root = support.appendingPathComponent("matches", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        excludeFromBackup(root)
    }

    private func excludeFromBackup(_ url: URL) {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func matchDir(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }
    private func jsonURL(_ id: String) -> URL { matchDir(id).appendingPathComponent("match.json.gz") }
    private func metaURL(_ id: String) -> URL { matchDir(id).appendingPathComponent("meta.json") }

    func meta(for id: String) -> CachedMatchMeta? {
        guard let data = try? Data(contentsOf: metaURL(id)) else { return nil }
        return try? decoder.decode(CachedMatchMeta.self, from: data)
    }

    /// All the cached matches, the last opened first.
    func listMeta() -> [CachedMatchMeta] {
        guard let ids = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return ids.compactMap { meta(for: $0) }.sorted { $0.lastOpenedAt > $1.lastOpenedAt }
    }

    func loadMatch(for id: String) throws -> MatchModel {
        let gzipped = try Data(contentsOf: jsonURL(id))
        let json = try gzipped.gunzipped()
        return try MatchModel.decode(from: json)
    }

    /// Saves an already compressed parsing result and its metadata. Overwrites a match with
    /// the same `id` (the same demo parsed again, for example after a format update).
    func store(id: String, gzippedJSON: Data, meta: CachedMatchMeta) throws {
        let dir = matchDir(id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try gzippedJSON.write(to: jsonURL(id), options: .atomic)
        try encoder.encode(meta).write(to: metaURL(id), options: .atomic)
        excludeFromBackup(dir)
    }

    /// Sets `lastOpenedAt` to now (the match was opened, or parsing it again was skipped).
    func touch(id: String) {
        guard var meta = meta(for: id) else { return }
        meta.lastOpenedAt = Date()
        try? encoder.encode(meta).write(to: metaURL(id), options: .atomic)
    }

    func delete(id: String) {
        try? FileManager.default.removeItem(at: matchDir(id))
    }

    /// Total cache size (bytes of compressed JSON, from `meta.sizeBytes`, without reading
    /// the files from disk again).
    var totalSizeBytes: Int {
        listMeta().reduce(0) { $0 + $1.sizeBytes }
    }

    /// Deletes the oldest matches (by `lastOpenedAt`) until the total size fits into
    /// `maxBytes` (the "maximum cache size" setting, stage I6). A match opened just now
    /// (for example, just imported) is the last to be deleted.
    func enforceSizeLimit(maxBytes: Int) {
        let newestFirst = listMeta()
        var total = newestFirst.reduce(0) { $0 + $1.sizeBytes }
        guard total > maxBytes else { return }
        for meta in newestFirst.reversed() {
            guard total > maxBytes else { break }
            delete(id: meta.id)
            total -= meta.sizeBytes
        }
    }
}
