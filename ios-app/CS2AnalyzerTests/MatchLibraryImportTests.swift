import XCTest
@testable import CS2Analyzer

/// End-to-end test of stage I9: choosing a file -> bridge -> `MatchStore` -> list. Like
/// `LocalParserTests`, it is skipped without `samples/test_demo.dem`.
final class MatchLibraryImportTests: XCTestCase {
    private func sampleDemoURL() -> URL? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("samples/test_demo.dem")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func makeIsolatedLibrary() -> MatchLibrary {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("match-library-import-test-\(UUID().uuidString)", isDirectory: true)
        return MatchLibrary(store: MatchStore(rootDirectory: tempDir))
    }

    func testImportAddsTheMatchAndSkipsReparsing() async throws {
        guard let demoURL = sampleDemoURL() else {
            throw XCTSkip("samples/test_demo.dem is missing (not in git)")
        }
        let library = makeIsolatedLibrary()
        var sawProgress = false

        let summary = try await library.importDemo(at: demoURL) { _ in sawProgress = true }

        XCTAssertTrue(sawProgress)
        XCTAssertEqual(summary.map, "de_mirage")
        XCTAssertEqual(summary.roundsCount, 10)
        XCTAssertTrue(library.items.contains { $0.id == summary.id })
        let opened = try await library.match(for: summary.id)
        XCTAssertEqual(opened.rounds.count, 10)

        // Importing the same demo again must not call the bridge, only check
        // the cache (`MatchStore`, sec. 9 of `docs/ipad-doc.md`) and update `lastOpenedAt`.
        var sawProgressAgain = false
        let summaryAgain = try await library.importDemo(at: demoURL) { _ in sawProgressAgain = true }

        XCTAssertFalse(sawProgressAgain)
        XCTAssertEqual(summaryAgain.id, summary.id)
    }

    // ---- cancelling (stage N4) -----------------------------------------------------------------------

    private func makeJunkFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).dem")
        try Data("not a demo".utf8).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func leftoverImportTempFiles() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return Set(names.filter { $0.hasPrefix("import-") && $0.hasSuffix(".json.gz") })
    }

    func testCancelledBeforeStartThrowsCancelledAndStoresNothing() async throws {
        let junk = try makeJunkFile() // no demo is needed: the cancellation works before the bridge is called
        let library = makeIsolatedLibrary()
        await library.load()
        let itemsBefore = library.items
        XCTAssertEqual(itemsBefore.count, 2)
        let token = ParseCancellation()
        token.cancel()
        var progressCalls = 0

        do {
            _ = try await library.importDemo(at: junk, cancellation: token) { _ in progressCalls += 1 }
            XCTFail("expected a cancellation")
        } catch LocalParserError.cancelled {
            // expected
        }

        XCTAssertEqual(progressCalls, 0)
        XCTAssertEqual(library.items, itemsBefore)
        XCTAssertEqual(library.cacheSizeBytes, 0)
    }

    func testWithoutCancelAJunkFileIsAParseFailureNotACancellation() async throws {
        let junk = try makeJunkFile()
        let library = makeIsolatedLibrary()

        do {
            _ = try await library.importDemo(at: junk) { _ in }
            XCTFail("expected a parsing error")
        } catch LocalParserError.cancelled {
            XCTFail("without cancelling it must not be .cancelled")
        } catch LocalParserError.parseFailed {
            // expected
        }
    }

    func testCancellingDuringTheParseStoresNothingLeavesNoTempFilesAndALaterImportWorks() async throws {
        guard let demoURL = sampleDemoURL() else {
            throw XCTSkip("samples/test_demo.dem is missing (not in git)")
        }
        let library = makeIsolatedLibrary()
        await library.load()
        let itemsBefore = library.items
        XCTAssertEqual(itemsBefore.count, 2)
        let tempFilesBefore = leftoverImportTempFiles()
        let token = ParseCancellation()
        var stages: [ParseStage] = []

        do {
            _ = try await library.importDemo(at: demoURL, cancellation: token) { progress in
                stages.append(progress.stage)
                if progress.stage == .players { token.cancel() }
            }
            XCTFail("expected a cancellation")
        } catch LocalParserError.cancelled {
            // expected
        }

        // The token must reach the bridge: the parsing stops inside the pass and does not run to the end
        // (or the result is "cancelled" only before writing, and the price of cancelling is the whole parsing).
        XCTAssertEqual(stages, [.events, .players])

        XCTAssertEqual(library.items, itemsBefore, "the list does not change after cancelling")
        XCTAssertEqual(library.cacheSizeBytes, 0, "nothing is written to the cache after cancelling")
        XCTAssertEqual(leftoverImportTempFiles(), tempFilesBefore, "the temporary file must be deleted")

        // Nothing is stuck: the next import of the same file with a new token passes.
        let summary = try await library.importDemo(at: demoURL, cancellation: ParseCancellation()) { _ in }
        XCTAssertEqual(summary.map, "de_mirage")
        XCTAssertTrue(library.items.contains { $0.id == summary.id })
        XCTAssertGreaterThan(library.cacheSizeBytes, 0)
    }
}
