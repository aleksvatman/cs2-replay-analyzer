import XCTest
@testable import CS2Analyzer

/// Test through the real C interface of `ios-bridge` (stage I8), not through `parser-core` directly,
/// so it is skipped without `samples/test_demo.dem`, like the tests of `parser-core`/`ios-bridge`
/// themselves (demos are not in git).
final class LocalParserTests: XCTestCase {
    private func sampleDemoPath() -> String? {
        let path = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CS2AnalyzerTests
            .deletingLastPathComponent() // ios-app
            .deletingLastPathComponent() // repository root
            .appendingPathComponent("samples/test_demo.dem").path
        return FileManager.default.fileExists(atPath: path) ? path : nil
    }

    func testParsesTheSampleDemoAndReportsProgress() throws {
        guard let demoPath = sampleDemoPath() else {
            throw XCTSkip("samples/test_demo.dem is missing (not in git)")
        }
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-parser-test-\(UUID().uuidString).json.gz")
        defer { try? FileManager.default.removeItem(at: outURL) }

        var stages: [ParseStage] = []
        try LocalParser.parse(demoPath: demoPath, outPath: outURL.path) { progress in
            stages.append(progress.stage)
        }

        XCTAssertEqual(stages.last, .done)

        let gzipped = try Data(contentsOf: outURL)
        let json = try gzipped.gunzipped()
        let match = try MatchModel.decode(from: json)
        XCTAssertEqual(match.map, "de_mirage")
        XCTAssertEqual(match.rounds.count, 10)
    }

    func testMissingDemoReportsAnErrorWithoutCrashing() {
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-parser-missing-\(UUID().uuidString).json.gz")

        XCTAssertThrowsError(
            try LocalParser.parse(demoPath: "/no/such/demo.dem", outPath: outURL.path, onProgress: { _ in })
        ) { error in
            XCTAssertTrue(error is LocalParserError)
        }
    }

    // ---- cancelling (stage N4) -----------------------------------------------------------------------

    private func tempOut(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("local-parser-\(name)-\(UUID().uuidString).json.gz")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func assertCancelled(_ error: Error, file: StaticString = #filePath, line: UInt = #line) {
        guard case LocalParserError.cancelled = error else {
            return XCTFail("expected .cancelled, got \(error)", file: file, line: line)
        }
    }

    func testATokenCancelledBeforeTheCallThrowsCancelledAndWritesNothing() throws {
        guard let demoPath = sampleDemoPath() else { throw XCTSkip("samples/test_demo.dem is missing (not in git)") }
        let out = tempOut("pre")
        let token = ParseCancellation()
        token.cancel()
        var progressCalls = 0

        XCTAssertThrowsError(
            try LocalParser.parse(demoPath: demoPath, outPath: out.path, cancellation: token) { _ in progressCalls += 1 }
        ) { assertCancelled($0) }

        XCTAssertEqual(progressCalls, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testCancellingMidParseStopsInsideThePassAndWritesNothing() throws {
        guard let demoPath = sampleDemoPath() else { throw XCTSkip("samples/test_demo.dem is missing (not in git)") }
        let out = tempOut("mid")
        let token = ParseCancellation()
        var stages: [ParseStage] = []

        XCTAssertThrowsError(
            try LocalParser.parse(demoPath: demoPath, outPath: out.path, cancellation: token) { progress in
                stages.append(progress.stage)
                if progress.stage == .players { token.cancel() }
            }
        ) { assertCancelled($0) }

        XCTAssertEqual(stages, [.events, .players], "the parsing must stop inside the players pass")
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testAnUncancelledTokenParsesLikeNoToken() throws {
        guard let demoPath = sampleDemoPath() else { throw XCTSkip("samples/test_demo.dem is missing (not in git)") }
        let plain = tempOut("plain")
        let withToken = tempOut("token")

        try LocalParser.parse(demoPath: demoPath, outPath: plain.path) { _ in }
        try LocalParser.parse(demoPath: demoPath, outPath: withToken.path, cancellation: ParseCancellation()) { _ in }

        XCTAssertEqual(try Data(contentsOf: plain), try Data(contentsOf: withToken))
    }

    func testAFreshTokenWorksAfterACancelledParse() throws {
        guard let demoPath = sampleDemoPath() else { throw XCTSkip("samples/test_demo.dem is missing (not in git)") }
        let cancelledToken = ParseCancellation()
        cancelledToken.cancel()
        XCTAssertThrowsError(
            try LocalParser.parse(demoPath: demoPath, outPath: tempOut("a").path, cancellation: cancelledToken) { _ in }
        )

        let out = tempOut("b")
        XCTAssertNoThrow(
            try LocalParser.parse(demoPath: demoPath, outPath: out.path, cancellation: ParseCancellation()) { _ in }
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
    }

    func testBadInputStaysAParseFailureEvenWithACancelledToken() {
        // The bridge contract (as in `parser-core`): the demo signature is checked before the token, so
        // a junk file is a parsing error both with and without cancelling, not a cancellation.
        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).dem")
        try? Data("not a demo".utf8).write(to: junk)
        addTeardownBlock { try? FileManager.default.removeItem(at: junk) }
        let cancelled = ParseCancellation()
        cancelled.cancel()

        for (name, token) in [("j1", ParseCancellation?.none), ("j2", .some(cancelled))] {
            XCTAssertThrowsError(
                try LocalParser.parse(demoPath: junk.path, outPath: tempOut(name).path, cancellation: token) { _ in }
            ) { error in
                guard case LocalParserError.parseFailed = error else {
                    return XCTFail("expected .parseFailed (\(name)), got \(error)")
                }
            }
        }
    }
}
