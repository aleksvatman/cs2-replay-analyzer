import Foundation
import IosBridge

/// Cancellation token: a wrapper over `Cs2CancelToken` from `ios-bridge` (stage N3). A new one is created
/// for every parsing (a cancelled token is cancelled forever), `cancel()` can be called from any
/// thread and repeatedly. `LocalParser.parse` holds a strong reference to the token during the whole call,
/// so the C token cannot be freed in `deinit` while the parsing is running.
final class ParseCancellation: @unchecked Sendable {
    let rawToken: OpaquePointer
    private let lock = NSLock()
    private var cancelled = false

    init() {
        rawToken = cs2_cancel_token_new()
    }

    deinit {
        cs2_cancel_token_free(rawToken)
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
        cs2_cancel_token_cancel(rawToken)
    }

    /// For the places between heavy steps (hashing, writing to the cache): stops the work if
    /// cancelling has already been requested.
    func throwIfCancelled() throws {
        if isCancelled { throw LocalParserError.cancelled }
    }
}
