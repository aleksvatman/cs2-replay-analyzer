import Foundation

/// То, что `ImportCoordinator` требует от источника импорта: `MatchLibrary` в приложении, подмена
/// с управляемым временем в тестах (состояния координатора проверяются без моста и без демки).
protocol DemoImporting: AnyObject {
    func importDemo(
        at url: URL,
        cancellation: ParseCancellation,
        onProgress: @escaping (ParseProgress) -> Void
    ) async throws -> MatchSummary
}

extension MatchLibrary: DemoImporting {}
