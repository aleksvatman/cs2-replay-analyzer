import Foundation
import Observation

/// The match shown in the detail column. Reading a cached match takes seconds on an old iPad, so it runs in
/// the background and the screen shows a loading indicator meanwhile.
@MainActor
@Observable
final class MatchOpener {
    enum State: Equatable {
        case loading
        case loaded(MatchModel)
        case failed(String)
    }

    private var openedID: String?
    private var current: State = .loading
    /// Tells the last request from the earlier ones: their results are dropped.
    private var request = 0

    /// State of the match `id`. Until `open` is called for it, the match counts as loading, so the previous
    /// match never shows up under a new selection.
    func state(for id: String) -> State {
        openedID == id ? current : .loading
    }

    func open(_ id: String, using load: (String) async throws -> MatchModel) async {
        request += 1
        let request = request
        openedID = id
        current = .loading
        do {
            let match = try await load(id)
            if request == self.request { current = .loaded(match) }
        } catch {
            if request == self.request { current = .failed(error.localizedDescription) }
        }
    }
}
