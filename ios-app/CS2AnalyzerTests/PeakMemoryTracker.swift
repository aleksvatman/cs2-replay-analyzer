import Dispatch
import Foundation

/// Polls the resident memory of the process in the background during a long synchronous operation
/// (the I10 measurements): `residentMemoryBytes()` alone gives only the value at the moment of the call,
/// and the peak inside `LocalParser.parse` (the call itself blocks the thread) has to be caught
/// by another thread.
final class PeakMemoryTracker {
    private var timer: DispatchSourceTimer?
    private var peakBytes: UInt64 = 0
    private let queue = DispatchQueue(label: "peak-memory-tracker")

    func start(intervalMs: Int = 50) {
        peakBytes = residentMemoryBytes()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(intervalMs))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let current = residentMemoryBytes()
            if current > self.peakBytes { self.peakBytes = current }
        }
        timer.resume()
        self.timer = timer
    }

    @discardableResult
    func stop() -> UInt64 {
        timer?.cancel()
        timer = nil
        return peakBytes
    }
}
