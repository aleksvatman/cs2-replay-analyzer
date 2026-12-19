import XCTest
@testable import CS2Analyzer

/// Measures the time and memory of parsing through `ios-bridge` on a device (stage I10,
/// `docs/parser-doc.md` sec. 7 item 10; `docs/ipad-doc.md` sec. 10/14). The numbers are printed to the test log
/// and not written to `docs/measurements.md` directly: that file belongs to the parser/server
/// (`docs/ipad-doc.md` sec. 2) and is changed only with the owner's permission.
///
/// Neither demo is in git: the tests are skipped without them, like the other tests on
/// real demos in this project.
final class LocalParserPerformanceTests: XCTestCase {
    /// On the simulator the test process sees the Mac's disk directly, so the path in `samples/`
    /// of the repository simply exists. On a real device it does not: the file has to be
    /// put into the app's `Documents` beforehand (for example, `xcrun devicectl device copy to
    /// --domain-type appDataContainer --domain-identifier com.avatman.cs2analyzer`); the test
    /// checks both places and is skipped if the demo is in neither.
    private func demoPath(fileName: String, repoRelative: String) -> String? {
        let hostPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CS2AnalyzerTests
            .deletingLastPathComponent() // ios-app
            .deletingLastPathComponent() // repository root
            .appendingPathComponent(repoRelative).path
        if FileManager.default.fileExists(atPath: hostPath) { return hostPath }

        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName).path
        return FileManager.default.fileExists(atPath: documentsPath) ? documentsPath : nil
    }

    func testShortDemoTimeAndMemory() throws {
        guard let demoPath = demoPath(fileName: "test_demo.dem", repoRelative: "samples/test_demo.dem") else {
            throw XCTSkip("test_demo.dem is neither in samples/ nor in the app's Documents")
        }
        try measureParse(demoPath: demoPath, label: "short demo (58 MB, de_mirage, 10 rounds)")
    }

    func testFullMatchTimeAndMemory() throws {
        guard let demoPath = demoPath(
            fileName: "natus-vincere-vs-falcons-m1-ancient.dem",
            repoRelative: "samples/natus-vincere-vs-falcons-m1-ancient.dem"
        ) else {
            throw XCTSkip("the full match is neither in samples/ nor in the app's Documents")
        }
        try measureParse(demoPath: demoPath, label: "full match (410 MB, de_ancient, 24 rounds)")
    }

    private func measureParse(demoPath: String, label: String) throws {
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("i10-perf-\(UUID().uuidString).json.gz")
        defer { try? FileManager.default.removeItem(at: outURL) }

        let baselineBytes = residentMemoryBytes()
        let tracker = PeakMemoryTracker()
        tracker.start()
        let start = CFAbsoluteTimeGetCurrent()

        try LocalParser.parse(demoPath: demoPath, outPath: outURL.path, onProgress: { _ in })

        let elapsed = CFAbsoluteTimeGetCurrent() - start
        let peakBytes = tracker.stop()

        let outputSize = (try? FileManager.default.attributesOfItem(atPath: outURL.path)[.size] as? Int) ?? nil
        let footprintMB = Double(peakBytes &- baselineBytes) / 1_048_576
        let peakMB = Double(peakBytes) / 1_048_576
        let outputKB = outputSize.map { Double($0) / 1024 }

        print("""
        [I10] \(label): \
        time \(String(format: "%.1f", elapsed)) s, \
        resident growth \(String(format: "%.0f", footprintMB)) MB, \
        peak resident \(String(format: "%.0f", peakMB)) MB, \
        result \(outputKB.map { String(format: "%.0f KB", $0) } ?? "?")
        """)

        XCTAssertTrue(FileManager.default.fileExists(atPath: outURL.path))
    }
}
