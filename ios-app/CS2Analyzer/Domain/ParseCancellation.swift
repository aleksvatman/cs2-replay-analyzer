import Foundation
import IosBridge

/// Токен отмены разбора: обёртка над `Cs2CancelToken` из `ios-bridge` (этап N3). Создаётся на
/// каждый разбор заново (отменённый токен отменён навсегда), `cancel()` можно звать с любого
/// потока и повторно. `LocalParser.parse` держит токен сильной ссылкой на всё время вызова,
/// поэтому освобождение C-токена в `deinit` не может случиться во время разбора.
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

    /// Для мест между тяжёлыми шагами (хеширование, запись в кэш): прерывает работу, если
    /// отмена уже запрошена.
    func throwIfCancelled() throws {
        if isCancelled { throw LocalParserError.cancelled }
    }
}
