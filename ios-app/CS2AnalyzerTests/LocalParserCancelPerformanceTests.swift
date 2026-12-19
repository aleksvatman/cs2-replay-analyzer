import XCTest
@testable import CS2Analyzer

/// Measures cancelling on a device (stage N4): how long it takes from `cancel()` to the return of
/// `LocalParser.parse` and how much memory is freed. Like `LocalParserPerformanceTests` (I10), it
/// prints the numbers to the log (they do not go to `docs/measurements.md` without the owner's permission) and
/// is skipped without a demo (looks in `samples/` of the repository, then in the app's `Documents`).
final class LocalParserCancelPerformanceTests: XCTestCase {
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

    func testCancelLatencyOnTheShortDemo() throws {
        guard let path = demoPath(fileName: "test_demo.dem", repoRelative: "samples/test_demo.dem") else {
            throw XCTSkip("test_demo.dem is neither in samples/ nor in the app's Documents")
        }
        try measureCancel(demoPath: path, label: "short demo (58 MB)", delayAfterPlayersStart: 0.3)
    }

    func testCancelLatencyOnTheFullMatch() throws {
        guard let path = demoPath(
            fileName: "natus-vincere-vs-falcons-m1-ancient.dem",
            repoRelative: "samples/natus-vincere-vs-falcons-m1-ancient.dem"
        ) else {
            throw XCTSkip("the full match is neither in samples/ nor in the app's Documents")
        }
        try measureCancel(demoPath: path, label: "full match (410 MB)", delayAfterPlayersStart: 3)
    }

    private final class Timings: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelCalledAt: CFAbsoluteTime = 0
        private var returnedAt: CFAbsoluteTime = 0
        private var error: Error?
        func markCancel() { lock.withLock { cancelCalledAt = CFAbsoluteTimeGetCurrent() } }
        func markReturn(_ error: Error?) { lock.withLock { returnedAt = CFAbsoluteTimeGetCurrent(); self.error = error } }
        var snapshot: (cancelledAt: CFAbsoluteTime, returnedAt: CFAbsoluteTime, error: Error?) {
            lock.withLock { (cancelCalledAt, returnedAt, error) }
        }
    }

    /// Starts the parsing in the background, cancels it `delayAfterPlayersStart` seconds after the start of the
    /// players pass and measures how soon `parse` returned and how much memory stayed in use.
    private func measureCancel(demoPath: String, label: String, delayAfterPlayersStart: TimeInterval) throws {
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("n4-cancel-\(UUID().uuidString).json.gz")
        defer { try? FileManager.default.removeItem(at: outURL) }

        let cancellation = ParseCancellation()
        let timings = Timings()
        let finished = expectation(description: "parse returned")
        let baselineBytes = residentMemoryBytes()
        let tracker = PeakMemoryTracker()
        tracker.start()

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try LocalParser.parse(demoPath: demoPath, outPath: outURL.path, cancellation: cancellation) { progress in
                    if progress.stage == .players {
                        DispatchQueue.global().asyncAfter(deadline: .now() + delayAfterPlayersStart) {
                            timings.markCancel()
                            cancellation.cancel()
                        }
                    }
                }
                timings.markReturn(nil)
            } catch {
                timings.markReturn(error)
            }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 180)
        let peakBytes = tracker.stop()

        let result = timings.snapshot
        guard case LocalParserError.cancelled? = result.error else {
            return XCTFail("expected .cancelled, got \(String(describing: result.error)); the cancellation goal is not reached " +
                           "(the parsing may have ended before the delay of \(delayAfterPlayersStart) s)")
        }
        let latency = result.returnedAt - result.cancelledAt
        // Let the system take the pages back, then read the memory left after the return.
        Thread.sleep(forTimeInterval: 1)
        let afterBytes = residentMemoryBytes()

        let line = "[N4] cancelling, \(label): " +
            "from cancel() to the return \(String(format: "%.3f", latency)) s, " +
            "peak resident \(String(format: "%.0f", Double(peakBytes) / 1_048_576)) MB, " +
            "growth before cancelling \(String(format: "%.0f", Double(peakBytes &- baselineBytes) / 1_048_576)) MB, " +
            "resident 1 s after cancelling \(String(format: "%.0f", Double(afterBytes) / 1_048_576)) MB " +
            "(baseline \(String(format: "%.0f", Double(baselineBytes) / 1_048_576)) MB)"
        print(line)
        // The activity name gets into the xcresult (xcodebuild does not show the test's stdout):
        // `xcrun xcresulttool get test-results activities --path <bundle> --test-id <test>`.
        XCTContext.runActivity(named: line) { _ in }

        XCTAssertFalse(FileManager.default.fileExists(atPath: outURL.path), "a cancelled parsing leaves no file")
        XCTAssertLessThan(latency, 2.0, "cancelling must work within a demo frame, not at the end of the pass")
    }
}
