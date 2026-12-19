import XCTest
@testable import CS2Analyzer

/// Тесты на подложенные вручную матчи (этап I2). Тест hosted (`TEST_HOST`), поэтому
/// `Bundle.main` внутри него — это бандл приложения `CS2Analyzer`, с тем же
/// `Resources/SampleMatches`, что видит сама `MatchLibrary`.
///
/// Каждый тест даёт `MatchLibrary` свой временный `MatchStore` (не настоящий кэш
/// `Application Support`) — иначе матчи, разобранные вручную при проверке на симуляторе
/// (этап I9), попали бы в `items` и сломали бы точные проверки количества ниже.
final class MatchLibraryTests: XCTestCase {
    private func makeIsolatedLibrary() -> MatchLibrary { MatchLibrary(store: makeStore()) }

    private func makeStore() -> MatchStore {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("match-library-test-\(UUID().uuidString)", isDirectory: true)
        return MatchStore(rootDirectory: tempDir)
    }

    func testNothingIsReadUntilLoadIsCalled() {
        let library = makeIsolatedLibrary()
        XCTAssertTrue(library.isLoading, "the interface shows the loading indicator from the first frame")
        XCTAssertEqual(library.items, [])
    }

    @MainActor
    func testLoadsBundledSampleMatches() async throws {
        let library = makeIsolatedLibrary()
        await library.load()

        XCTAssertFalse(library.isLoading)

        XCTAssertEqual(library.loadErrors, [])
        XCTAssertEqual(library.items.count, 2)

        let mirage = try XCTUnwrap(library.items.first { $0.id == "sample-mirage" })
        XCTAssertEqual(mirage.map, "de_mirage")
        XCTAssertEqual(mirage.roundsCount, 10)
        XCTAssertEqual(mirage.scoreT, 8)
        XCTAssertEqual(mirage.scoreCT, 2)

        let ancient = try XCTUnwrap(library.items.first { $0.id == "sample-ancient" })
        XCTAssertEqual(ancient.map, "de_ancient")
        XCTAssertEqual(ancient.roundsCount, 24)
        XCTAssertEqual(ancient.scoreT, 11)
        XCTAssertEqual(ancient.scoreCT, 13)

        let openedMirage = try await library.match(for: "sample-mirage")
        XCTAssertEqual(openedMirage.map, "de_mirage")
        let openedAncient = try await library.match(for: "sample-ancient")
        XCTAssertEqual(openedAncient.map, "de_ancient")
        do {
            _ = try await library.match(for: "no-such-id")
            XCTFail("an unknown match must not open")
        } catch {}
    }

    /// A match that gets into the cache while the samples are being decoded is in the list right away and
    /// stays there after the loading ends, next to the samples.
    @MainActor
    func testMatchCachedDuringTheLoadingIsNotLost() async throws {
        let store = makeStore()
        let library = MatchLibrary(store: store)
        let loading = Task { await library.load() }
        await Task.yield()
        try cacheSample(id: "cached", in: store)
        library.enforceCacheLimit() // reads the cache again, like an import does
        XCTAssertEqual(library.items.map(\.id), ["cached"])
        XCTAssertTrue(library.isLoading)

        await loading.value
        XCTAssertEqual(library.items.map(\.id), ["sample-mirage", "sample-ancient", "cached"])
    }

    @MainActor
    func testCachedMatchOpensAndADeletedOneDoesNot() async throws {
        let store = makeStore()
        try cacheSample(id: "cached", in: store)
        let library = MatchLibrary(store: store)
        await library.load()

        let match = try await library.match(for: "cached")
        XCTAssertEqual(match.map, "de_mirage")
        XCTAssertEqual(match.rounds.count, 10)

        library.deleteCached(id: "cached")
        XCTAssertEqual(library.items.map(\.id), ["sample-mirage", "sample-ancient"])
        do {
            _ = try await library.match(for: "cached")
            XCTFail("the match is deleted, the copy in memory must go too")
        } catch {}
    }

    private func cacheSample(id: String, in store: MatchStore) throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sample_mirage", withExtension: "json.gz"))
        let data = try Data(contentsOf: url)
        try store.store(id: id, gzippedJSON: data, meta: CachedMatchMeta(
            id: id, map: "de_mirage", scoreT: 8, scoreCT: 2, roundsCount: 10, playersCount: 10,
            schemaVersion: supportedSchemaVersion, parsedAt: Date(), lastOpenedAt: Date(), sizeBytes: data.count
        ))
    }

    @MainActor
    func testPlayerNameLookup() async throws {
        let library = makeIsolatedLibrary()
        await library.load()
        let match = try await library.match(for: "sample-mirage")
        let firstPlayer = try XCTUnwrap(match.players.first)

        XCTAssertEqual(match.playerName(firstPlayer.index), firstPlayer.name)
        XCTAssertNil(match.playerName(-1))
    }
}
