import XCTest
@testable import CS2Analyzer

/// Подмена `MatchLibrary` для `ImportCoordinator` (этап N4): время управляется тестом, моста и
/// демки нет — состояния координатора проверяются изолированно. `importDemo` зависает, пока
/// тест не вызовет `finish`, и отдаёт тесту токен отмены и колбэк прогресса.
private enum FakeImporterError: Error { case calledWhileRunning }

private final class FakeImporter: DemoImporting, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<MatchSummary, Error>?
    private var progressCallback: ((ParseProgress) -> Void)?
    private var tokens: [ParseCancellation] = []
    private var attempts = 0

    var isWaiting: Bool { lock.withLock { continuation != nil } }
    var callCount: Int { lock.withLock { attempts } }
    var lastToken: ParseCancellation? { lock.withLock { tokens.last } }
    var allTokens: [ParseCancellation] { lock.withLock { tokens } }

    func importDemo(
        at url: URL, cancellation: ParseCancellation, onProgress: @escaping (ParseProgress) -> Void
    ) async throws -> MatchSummary {
        // Второй параллельный вызов — ошибка координатора; падаем сразу, а не виснем навсегда.
        let alreadyRunning = lock.withLock { () -> Bool in
            attempts += 1
            return continuation != nil
        }
        if alreadyRunning { throw FakeImporterError.calledWhileRunning }
        return try await withCheckedThrowingContinuation { continuation in
            lock.withLock {
                self.continuation = continuation
                self.progressCallback = onProgress
                self.tokens.append(cancellation)
            }
        }
    }

    func emitProgress(_ progress: ParseProgress) {
        let callback = lock.withLock { progressCallback }
        callback?(progress)
    }

    func finish(_ result: Result<MatchSummary, Error>) {
        let continuation = lock.withLock { () -> CheckedContinuation<MatchSummary, Error>? in
            let c = self.continuation
            self.continuation = nil
            return c
        }
        continuation?.resume(with: result)
    }
}

@MainActor
final class ImportCoordinatorTests: XCTestCase {
    private let summary = MatchSummary(
        id: "abc", map: "de_mirage", scoreT: 8, scoreCT: 2, roundsCount: 10, playersCount: 10
    )
    private let url = URL(fileURLWithPath: "/tmp/fake.dem")

    private func makeCoordinator() -> (ImportCoordinator, ErrorLog) {
        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("import-coordinator-test-\(UUID().uuidString).json")
        let log = ErrorLog(fileURL: logURL)
        addTeardownBlock { try? FileManager.default.removeItem(at: logURL) }
        return (ImportCoordinator(errorLog: log), log)
    }

    /// Ждёт условие, не гадая со временем: опрашивает главный поток до таймаута.
    private func waitUntil(_ description: String, timeout: TimeInterval = 3, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { XCTFail("не дождались: \(description)"); return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// Даёт отложенным `Task { @MainActor }` шанс выполниться, когда нужно проверить, что
    /// состояние НЕ изменилось.
    private func letPendingTasksRun() async {
        try? await Task.sleep(nanoseconds: 60_000_000)
    }

    private func startImport(
        _ coordinator: ImportCoordinator, _ importer: FakeImporter
    ) async -> Task<MatchSummary?, Never> {
        let task = Task { await coordinator.importDemo(self.url, into: importer) }
        await waitUntil("импортёр начал работу") { importer.isWaiting }
        return task
    }

    // ---- ImportState ------------------------------------------------------------------------------

    func testStatePropertiesForEveryCase() {
        let parsing = ImportState.parsing(ParseProgress(stage: .players, percent: 30))
        XCTAssertFalse(ImportState.idle.isBusy)
        XCTAssertTrue(parsing.isBusy)
        XCTAssertTrue(ImportState.cancelling.isBusy)
        XCTAssertFalse(ImportState.failed("x").isBusy)

        XCTAssertTrue(parsing.canCancel)
        XCTAssertFalse(ImportState.idle.canCancel)
        XCTAssertFalse(ImportState.cancelling.canCancel, "повторно отменять нельзя")
        XCTAssertFalse(ImportState.failed("x").canCancel)
    }

    // ---- обычный ход -----------------------------------------------------------------------------

    func testSuccessReturnsTheSummaryAndGoesIdle() async {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        XCTAssertEqual(coordinator.state, .parsing(ParseProgress(stage: .events, percent: 0)))

        importer.finish(.success(summary))

        let result = await task.value
        XCTAssertEqual(result, summary)
        XCTAssertEqual(coordinator.state, .idle)
        XCTAssertTrue(log.load().isEmpty)
    }

    func testProgressIsReflectedWhileParsing() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        importer.emitProgress(ParseProgress(stage: .grenades, percent: 65))

        await waitUntil("прогресс дошёл до координатора") {
            coordinator.state == .parsing(ParseProgress(stage: .grenades, percent: 65))
        }
        importer.finish(.success(summary))
        _ = await task.value
    }

    func testFailureShowsTheMessageAndIsLogged() async {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        importer.finish(.failure(LocalParserError.parseFailed("повреждена")))

        let result = await task.value
        XCTAssertNil(result)
        guard case .failed(let message) = coordinator.state else {
            return XCTFail("ожидали .failed, получили \(coordinator.state)")
        }
        XCTAssertTrue(message.contains("повреждена"))
        XCTAssertEqual(log.load().count, 1)
    }

    // ---- отмена ----------------------------------------------------------------------------------

    func testCancelSignalsTheImporterThenReturnsToIdleWithoutLoggingAnError() async throws {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        let token = try XCTUnwrap(importer.lastToken)
        XCTAssertFalse(token.isCancelled)

        coordinator.cancel()

        XCTAssertEqual(coordinator.state, .cancelling)
        XCTAssertTrue(token.isCancelled, "импортёр должен получить сигнал отмены")

        importer.finish(.failure(LocalParserError.cancelled))

        let result = await task.value
        XCTAssertNil(result)
        XCTAssertEqual(coordinator.state, .idle, "отмена не ошибка: лист закрывается")
        XCTAssertTrue(log.load().isEmpty, "отмена не пишется в журнал ошибок")
    }

    func testCancelWithoutAnImportDoesNothing() {
        let (coordinator, _) = makeCoordinator()
        coordinator.cancel()
        XCTAssertEqual(coordinator.state, .idle)

        coordinator.reportPickerFailure(CocoaError(.userCancelled))
        let failed = coordinator.state
        coordinator.cancel()
        XCTAssertEqual(coordinator.state, failed, "ошибку отмена не стирает")
    }

    func testSecondCancelIsIgnored() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        coordinator.cancel()
        coordinator.cancel()

        XCTAssertEqual(coordinator.state, .cancelling)
        importer.finish(.failure(LocalParserError.cancelled))
        _ = await task.value
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testProgressArrivingAfterCancelDoesNotRevertTheState() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        coordinator.cancel()

        importer.emitProgress(ParseProgress(stage: .players, percent: 30))
        await letPendingTasksRun()

        XCTAssertEqual(coordinator.state, .cancelling)
        importer.finish(.failure(LocalParserError.cancelled))
        _ = await task.value
    }

    func testLateProgressAfterTheImportEndedDoesNotReopenTheSheet() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        importer.finish(.success(summary))
        _ = await task.value
        XCTAssertEqual(coordinator.state, .idle)

        importer.emitProgress(ParseProgress(stage: .done, percent: 100))
        await letPendingTasksRun()

        XCTAssertEqual(coordinator.state, .idle)
    }

    func testARealFailureWhileCancellingIsStillReported() async {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        coordinator.cancel()

        importer.finish(.failure(LocalParserError.io("диск полон")))

        _ = await task.value
        guard case .failed(let message) = coordinator.state else {
            return XCTFail("настоящая ошибка не должна теряться из-за отмены: \(coordinator.state)")
        }
        XCTAssertTrue(message.contains("диск полон"))
        XCTAssertEqual(log.load().count, 1)
    }

    func testAnImportThatFinishesDespiteCancelIsStillDelivered() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        coordinator.cancel()

        // Разбор успел закончиться раньше, чем увидел отмену: результат уже в кэше.
        importer.finish(.success(summary))

        let result = await task.value
        XCTAssertEqual(result, summary)
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testANewImportAfterACancelUsesAFreshToken() async throws {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()

        let first = await startImport(coordinator, importer)
        coordinator.cancel()
        importer.finish(.failure(LocalParserError.cancelled))
        _ = await first.value

        let second = await startImport(coordinator, importer)
        let tokens = importer.allTokens
        XCTAssertEqual(tokens.count, 2)
        XCTAssertTrue(tokens[0].isCancelled)
        XCTAssertFalse(tokens[1].isCancelled, "отменённый токен не должен переходить в следующий разбор")
        XCTAssertTrue(tokens[0] !== tokens[1])

        importer.finish(.success(summary))
        let result = await second.value
        XCTAssertEqual(result, summary)
    }

    func testASecondImportWhileBusyIsIgnored() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let first = await startImport(coordinator, importer)

        let second = await coordinator.importDemo(url, into: importer)

        XCTAssertNil(second)
        XCTAssertEqual(importer.callCount, 1, "второй импорт не должен дойти до импортёра")
        importer.finish(.success(summary))
        _ = await first.value
    }

    func testDismissErrorOnlyClearsAFailure() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        coordinator.dismissError()
        XCTAssertTrue(coordinator.state.isBusy, "лист нельзя закрыть посреди разбора")

        importer.finish(.failure(LocalParserError.parseFailed("x")))
        _ = await task.value
        coordinator.dismissError()
        XCTAssertEqual(coordinator.state, .idle)
    }
}
