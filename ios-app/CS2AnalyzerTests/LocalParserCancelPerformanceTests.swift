import XCTest
@testable import CS2Analyzer

/// Замер отмены разбора на устройстве (этап N4): сколько проходит от `cancel()` до возврата
/// `LocalParser.parse` и сколько памяти освобождается. Как `LocalParserPerformanceTests` (I10),
/// печатает числа в лог (в `docs/measurements.md` они не пишутся без разрешения владельца) и
/// пропускается без демки (ищет в `samples/` репозитория, затем в `Documents` приложения).
final class LocalParserCancelPerformanceTests: XCTestCase {
    private func demoPath(fileName: String, repoRelative: String) -> String? {
        let hostPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CS2AnalyzerTests
            .deletingLastPathComponent() // ios-app
            .deletingLastPathComponent() // корень репозитория
            .appendingPathComponent(repoRelative).path
        if FileManager.default.fileExists(atPath: hostPath) { return hostPath }
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName).path
        return FileManager.default.fileExists(atPath: documentsPath) ? documentsPath : nil
    }

    func testCancelLatencyOnTheShortDemo() throws {
        guard let path = demoPath(fileName: "test_demo.dem", repoRelative: "samples/test_demo.dem") else {
            throw XCTSkip("test_demo.dem не найдена ни в samples/, ни в Documents приложения")
        }
        try measureCancel(demoPath: path, label: "короткая демка (58 МБ)", delayAfterPlayersStart: 0.3)
    }

    func testCancelLatencyOnTheFullMatch() throws {
        guard let path = demoPath(
            fileName: "natus-vincere-vs-falcons-m1-ancient.dem",
            repoRelative: "samples/natus-vincere-vs-falcons-m1-ancient.dem"
        ) else {
            throw XCTSkip("полный матч не найден ни в samples/, ни в Documents приложения")
        }
        try measureCancel(demoPath: path, label: "полный матч (410 МБ)", delayAfterPlayersStart: 3)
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

    /// Запускает разбор в фоне, через `delayAfterPlayersStart` секунд после начала прохода игроков
    /// отменяет и измеряет, как быстро `parse` вернулся и сколько памяти осталось занято.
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
            return XCTFail("ожидали .cancelled, получили \(String(describing: result.error)); цель отмены не достигнута " +
                           "(разбор мог закончиться раньше задержки \(delayAfterPlayersStart) с)")
        }
        let latency = result.returnedAt - result.cancelledAt
        // Дать системе вернуть страницы и снять остаточную память после возврата.
        Thread.sleep(forTimeInterval: 1)
        let afterBytes = residentMemoryBytes()

        let line = "[N4] отмена, \(label): " +
            "задержка от cancel() до возврата \(String(format: "%.3f", latency)) с, " +
            "пиковый resident \(String(format: "%.0f", Double(peakBytes) / 1_048_576)) МБ, " +
            "прирост до отмены \(String(format: "%.0f", Double(peakBytes &- baselineBytes) / 1_048_576)) МБ, " +
            "resident через 1 с после отмены \(String(format: "%.0f", Double(afterBytes) / 1_048_576)) МБ " +
            "(база \(String(format: "%.0f", Double(baselineBytes) / 1_048_576)) МБ)"
        print(line)
        // Название активности попадает в xcresult (xcodebuild stdout теста не показывает):
        // `xcrun xcresulttool get test-results activities --path <bundle> --test-id <тест>`.
        XCTContext.runActivity(named: line) { _ in }

        XCTAssertFalse(FileManager.default.fileExists(atPath: outURL.path), "отменённый разбор не оставляет файл")
        XCTAssertLessThan(latency, 2.0, "отмена должна срабатывать в пределах кадра демки, а не конца прохода")
    }
}
