import Foundation

/// Reading of the in-game timer at a replay tick.
struct ClockReading: Equatable {
    enum Phase: Equatable {
        /// Freeze time: countdown to the start of the main time.
        case freeze
        /// Main round time.
        case live
        /// The bomb is planted: the bomb timer replaces the round timer.
        case bomb
    }

    let phase: Phase
    /// Seconds on the screen (rounded up, like in the game), not below zero.
    let seconds: Int

    /// "M:SS".
    var text: String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

/// In-game round timer. The values come from the demo data (`gameTimes`, `roundStarts`,
/// `roundTime`, `bomb.blowTime`, the format is in `docs/format.md`), they are not inferred.
enum GameClock {
    /// `nil` if there is no data (the match was parsed before N7b), a field of the current phase is missing
    /// or the timer is not shown: the bomb is defused.
    static func reading(round: Round, tick: Int) -> ClockReading? {
        guard let gameTimes = round.gameTimes, let roundStarts = round.roundStarts, !round.ticks.isEmpty else { return nil }
        let i = RoundSnapshot.index(atTick: tick, in: round)
        guard gameTimes.indices.contains(i), roundStarts.indices.contains(i) else { return nil }
        let now = gameTimes[i]

        if let plant = round.bomb.plantTick, round.ticks[i] >= plant, let blow = round.bomb.blowTime {
            // The bomb timer does not run after the defuse; in the game it is no longer on the screen.
            if round.bomb.endType == .defused, let end = round.bomb.endTick, tick >= end { return nil }
            return ClockReading(phase: .bomb, seconds: secondsUp(blow - now))
        }
        if now < roundStarts[i] {
            return ClockReading(phase: .freeze, seconds: secondsUp(roundStarts[i] - now))
        }
        guard let roundTime = round.roundTime else { return nil }
        return ClockReading(phase: .live, seconds: secondsUp(roundTime * 1000 - (now - roundStarts[i])))
    }

    /// Milliseconds -> seconds rounded up, not below zero.
    private static func secondsUp(_ ms: Int) -> Int { max(0, (ms + 999) / 1000) }
}
