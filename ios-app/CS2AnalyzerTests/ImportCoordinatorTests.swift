import XCTest
@testable import CS2Analyzer

/// Replacement of `MatchLibrary` for `ImportCoordinator` (stage N4): the test controls the timing, there is
/// no bridge and no demo, so the coordinator states are checked in isolation. `importDemo` hangs until
/// the test calls `finish`, and gives the test the cancellation token and the progress callback.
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
        // A second parallel call is a coordinator error; fail at once instead of hanging forever.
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

    /// Waits for a condition without guessing the time: polls the main thread until the timeout.
    private func waitUntil(_ description: String, timeout: TimeInterval = 3, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { XCTFail("timed out waiting: \(description)"); return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// Gives deferred `Task { @MainActor }` a chance to run when the test has to check that
    /// the state has NOT changed.
    private func letPendingTasksRun() async {
        try? await Task.sleep(nanoseconds: 60_000_000)
    }

    private func startImport(
        _ coordinator: ImportCoordinator, _ importer: FakeImporter
    ) async -> Task<MatchSummary?, Never> {
        let task = Task { await coordinator.importDemo(self.url, into: importer) }
        await waitUntil("the importer has started") { importer.isWaiting }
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
        XCTAssertFalse(ImportState.cancelling.canCancel, "it cannot be cancelled twice")
        XCTAssertFalse(ImportState.failed("x").canCancel)
    }

    // ---- normal flow -----------------------------------------------------------------------------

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

        await waitUntil("the progress has reached the coordinator") {
            coordinator.state == .parsing(ParseProgress(stage: .grenades, percent: 65))
        }
        importer.finish(.success(summary))
        _ = await task.value
    }

    func testFailureShowsTheMessageAndIsLogged() async {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        importer.finish(.failure(LocalParserError.parseFailed("corrupted")))

        let result = await task.value
        XCTAssertNil(result)
        guard case .failed(let message) = coordinator.state else {
            return XCTFail("expected .failed, got \(coordinator.state)")
        }
        XCTAssertTrue(message.contains("corrupted"))
        XCTAssertEqual(log.load().count, 1)
    }

    // ---- cancelling ----------------------------------------------------------------------------------

    func testCancelSignalsTheImporterThenReturnsToIdleWithoutLoggingAnError() async throws {
        let (coordinator, log) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        let token = try XCTUnwrap(importer.lastToken)
        XCTAssertFalse(token.isCancelled)

        coordinator.cancel()

        XCTAssertEqual(coordinator.state, .cancelling)
        XCTAssertTrue(token.isCancelled, "the importer must get the cancellation signal")

        importer.finish(.failure(LocalParserError.cancelled))

        let result = await task.value
        XCTAssertNil(result)
        XCTAssertEqual(coordinator.state, .idle, "cancelling is not an error: the sheet closes")
        XCTAssertTrue(log.load().isEmpty, "cancelling is not written to the error log")
    }

    func testCancelWithoutAnImportDoesNothing() {
        let (coordinator, _) = makeCoordinator()
        coordinator.cancel()
        XCTAssertEqual(coordinator.state, .idle)

        coordinator.reportPickerFailure(CocoaError(.userCancelled))
        let failed = coordinator.state
        coordinator.cancel()
        XCTAssertEqual(coordinator.state, failed, "cancelling does not erase an error")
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

        importer.finish(.failure(LocalParserError.io("disk is full")))

        _ = await task.value
        guard case .failed(let message) = coordinator.state else {
            return XCTFail("a real error must not be lost because of the cancellation: \(coordinator.state)")
        }
        XCTAssertTrue(message.contains("disk is full"))
        XCTAssertEqual(log.load().count, 1)
    }

    func testAnImportThatFinishesDespiteCancelIsStillDelivered() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)
        coordinator.cancel()

        // The parsing finished before it saw the cancellation: the result is already in the cache.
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
        XCTAssertFalse(tokens[1].isCancelled, "a cancelled token must not pass to the next parsing")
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
        XCTAssertEqual(importer.callCount, 1, "the second import must not reach the importer")
        importer.finish(.success(summary))
        _ = await first.value
    }

    func testDismissErrorOnlyClearsAFailure() async {
        let (coordinator, _) = makeCoordinator()
        let importer = FakeImporter()
        let task = await startImport(coordinator, importer)

        coordinator.dismissError()
        XCTAssertTrue(coordinator.state.isBusy, "the sheet cannot be closed in the middle of the parsing")

        importer.finish(.failure(LocalParserError.parseFailed("x")))
        _ = await task.value
        coordinator.dismissError()
        XCTAssertEqual(coordinator.state, .idle)
    }
}
