import Foundation

/// Clock of the round replay (`docs/ipad-doc.md` sec. 7): the current position is a game tick, not a
/// snapshot index. `advance(by:)` moves the tick by real time and playback speed;
/// the logic is separated from `Timer`/`TimelineView` so that a unit test can check it.
@Observable
final class ReplayClock {
    enum Speed: Double, CaseIterable, Identifiable {
        case quarter = 0.25
        case half = 0.5
        case normal = 1
        case double = 2
        case triple = 3

        var id: Double { rawValue }

        var label: String {
            switch self {
            case .quarter: return "0.25×"
            case .half: return "0.5×"
            case .normal: return "1×"
            case .double: return "2×"
            case .triple: return "3×"
            }
        }
    }

    let startTick: Int
    let endTick: Int
    private let tickRate: Int

    /// Tick with a fractional part: `tickRate` is ticks/s from the demo (`MatchModel.tickRate`), and
    /// at 1× the tick must grow by exactly `tickRate` a second, that is, the replay runs
    /// in real round time. The remainder has to be kept in `Double`: rounding to
    /// `Int` on every timer frame (30 Hz) systematically lags behind the real tick,
    /// which is invisible over short intervals but adds up to a noticeable lag over a whole round,
    /// and 1× looks slower than the real pace of the game.
    private var preciseTick: Double
    var isPlaying: Bool = false
    var speed: Speed = .normal

    var tick: Int { Int(preciseTick) }

    init(startTick: Int, endTick: Int, tickRate: Int) {
        self.startTick = startTick
        self.endTick = max(endTick, startTick)
        self.tickRate = max(tickRate, 1)
        self.preciseTick = Double(startTick)
    }

    /// Snapshot index (a step of `step` ticks, 4 in the format) for the current tick, not later than it.
    func snapshotIndex(step: Int = 4) -> Int {
        max(0, (tick - startTick) / step)
    }

    func seek(toTick newTick: Int) {
        preciseTick = Double(newTick.clamped(to: startTick...endTick))
        if tick >= endTick {
            isPlaying = false
        }
    }

    /// Moves the tick forward by `deltaSeconds` of real time if the replay is playing.
    /// Stops at `endTick` without passing it.
    func advance(by deltaSeconds: Double) {
        guard isPlaying, deltaSeconds > 0 else { return }
        let deltaTicks = deltaSeconds * Double(tickRate) * speed.rawValue
        let newTick = preciseTick + deltaTicks
        if newTick >= Double(endTick) {
            preciseTick = Double(endTick)
            isPlaying = false
        } else {
            preciseTick = max(Double(startTick), newTick)
        }
    }

    /// Stop and go back to the start of the round (the radar screen is closed).
    func reset() {
        isPlaying = false
        preciseTick = Double(startTick)
    }

    func togglePlay() {
        if tick >= endTick {
            preciseTick = Double(startTick)
        }
        isPlaying.toggle()
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
