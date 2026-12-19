import Foundation
import Observation

enum ImportState: Equatable {
    case idle
    case parsing(ParseProgress)
    /// Cancelling was requested, the parser is still getting to the nearest check (a demo frame) and freeing memory.
    case cancelling
    case failed(String)

    /// Work is in progress: another import and closing the sheet are unavailable.
    var isBusy: Bool {
        switch self {
        case .parsing, .cancelling: return true
        case .idle, .failed: return false
        }
    }

    /// "Cancel" can be pressed only while parsing is in progress, not twice.
    var canCancel: Bool {
        if case .parsing = self { return true }
        return false
    }
}

/// State of the demo import screen (stage I9): follows the progress of `DemoImporting.importDemo`
/// and its errors; the import itself is done by `MatchLibrary`, this class only reflects it in the UI.
/// Errors are also written to `ErrorLog` (stage I6, diagnostics in `SettingsView`). Cancelling (stage N4)
/// is not an error: the state goes back to `.idle` and nothing is written to the log.
@Observable
@MainActor
final class ImportCoordinator {
    private(set) var state: ImportState = .idle
    private let errorLog: ErrorLog
    private var cancellation: ParseCancellation?

    init(errorLog: ErrorLog = .shared) {
        self.errorLog = errorLog
    }

    func importDemo(_ url: URL, into importer: some DemoImporting) async -> MatchSummary? {
        guard !state.isBusy else { return nil }
        // A new token for every parsing: a cancelled token is cancelled forever.
        let cancellation = ParseCancellation()
        self.cancellation = cancellation
        defer { self.cancellation = nil }
        state = .parsing(ParseProgress(stage: .events, percent: 0))
        do {
            let summary = try await importer.importDemo(at: url, cancellation: cancellation) { [weak self] progress in
                Task { @MainActor in
                    // Late progress must neither bring a closed screen back nor turn
                    // the "Cancelling…" state back into parsing.
                    guard let self, case .parsing = self.state else { return }
                    self.state = .parsing(progress)
                }
            }
            state = .idle
            return summary
        } catch LocalParserError.cancelled {
            state = .idle
            return nil
        } catch {
            let message = error.localizedDescription
            state = .failed(message)
            errorLog.append("Demo import: \(message)")
            return nil
        }
    }

    /// Asks to stop the parsing in progress. Does nothing without one or when called again.
    func cancel() {
        guard state.canCancel else { return }
        state = .cancelling
        cancellation?.cancel()
    }

    func reportPickerFailure(_ error: Error) {
        let message = error.localizedDescription
        state = .failed(message)
        errorLog.append("File picker: \(message)")
    }

    func dismissError() {
        if case .failed = state { state = .idle }
    }
}
