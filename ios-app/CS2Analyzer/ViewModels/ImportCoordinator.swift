import Foundation
import Observation

enum ImportState: Equatable {
    case idle
    case parsing(ParseProgress)
    /// Отмена запрошена, разбор ещё доходит до ближайшей проверки (кадр демки) и освобождает память.
    case cancelling
    case failed(String)

    /// Идёт работа: повторный импорт и закрытие листа недоступны.
    var isBusy: Bool {
        switch self {
        case .parsing, .cancelling: return true
        case .idle, .failed: return false
        }
    }

    /// Кнопку «Отменить» можно нажать только пока идёт разбор, не повторно.
    var canCancel: Bool {
        if case .parsing = self { return true }
        return false
    }
}

/// Состояние экрана импорта демки (этап I9): следит за прогрессом `DemoImporting.importDemo`
/// и ошибками — сам импорт делает `MatchLibrary`, этот класс только отражает его на UI.
/// Ошибки ещё и пишутся в `ErrorLog` (этап I6, диагностика в `SettingsView`). Отмена (этап N4)
/// не ошибка: состояние возвращается в `.idle`, в журнал ничего не пишется.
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
        // Новый токен на каждый разбор: отменённый токен отменён навсегда.
        let cancellation = ParseCancellation()
        self.cancellation = cancellation
        defer { self.cancellation = nil }
        state = .parsing(ParseProgress(stage: .events, percent: 0))
        do {
            let summary = try await importer.importDemo(at: url, cancellation: cancellation) { [weak self] progress in
                Task { @MainActor in
                    // Запоздалый прогресс не должен ни «воскресить» закрытый экран, ни вернуть
                    // состояние «Отмена…» обратно в «Разбор».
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
            errorLog.append("Импорт демки: \(message)")
            return nil
        }
    }

    /// Просит остановить идущий разбор. Без разбора или повторно — ничего не делает.
    func cancel() {
        guard state.canCancel else { return }
        state = .cancelling
        cancellation?.cancel()
    }

    func reportPickerFailure(_ error: Error) {
        let message = error.localizedDescription
        state = .failed(message)
        errorLog.append("Выбор файла: \(message)")
    }

    func dismissError() {
        if case .failed = state { state = .idle }
    }
}
