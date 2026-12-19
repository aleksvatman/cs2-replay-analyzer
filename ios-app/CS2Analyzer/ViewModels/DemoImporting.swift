import Foundation

/// What `ImportCoordinator` needs from an import source: `MatchLibrary` in the app, a replacement
/// with controlled timing in tests (coordinator states are checked without the bridge and without a demo).
protocol DemoImporting: AnyObject {
    func importDemo(
        at url: URL,
        cancellation: ParseCancellation,
        onProgress: @escaping (ParseProgress) -> Void
    ) async throws -> MatchSummary
}

extension MatchLibrary: DemoImporting {}
