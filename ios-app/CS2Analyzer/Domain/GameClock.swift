import Foundation

/// Показание внутриигрового таймера на тик повтора.
struct ClockReading: Equatable {
    enum Phase: Equatable {
        /// Заморозка: отсчёт до начала основного времени.
        case freeze
        /// Основное время раунда.
        case live
        /// Бомба установлена: таймер бомбы заменяет таймер раунда.
        case bomb
    }

    let phase: Phase
    /// Секунды на экране (округлены вверх, как в игре), не меньше нуля.
    let seconds: Int

    /// «М:СС».
    var text: String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

/// Внутриигровой таймер раунда. Значения берутся из данных демки (`gameTimes`, `roundStarts`,
/// `roundTime`, `bomb.blowTime`, формат — `docs/format.md`), а не восстанавливаются по признакам.
enum GameClock {
    /// `nil`, если данных нет (матч разобран до N7b), не хватает поля для текущей фазы или таймер
    /// не показывается: бомба разминирована.
    static func reading(round: Round, tick: Int) -> ClockReading? {
        guard let gameTimes = round.gameTimes, let roundStarts = round.roundStarts, !round.ticks.isEmpty else { return nil }
        let i = RoundSnapshot.index(atTick: tick, in: round)
        guard gameTimes.indices.contains(i), roundStarts.indices.contains(i) else { return nil }
        let now = gameTimes[i]

        if let plant = round.bomb.plantTick, round.ticks[i] >= plant, let blow = round.bomb.blowTime {
            // После разминирования таймер бомбы не идёт; в игре его уже нет на экране.
            if round.bomb.endType == .defused, let end = round.bomb.endTick, tick >= end { return nil }
            return ClockReading(phase: .bomb, seconds: secondsUp(blow - now))
        }
        if now < roundStarts[i] {
            return ClockReading(phase: .freeze, seconds: secondsUp(roundStarts[i] - now))
        }
        guard let roundTime = round.roundTime else { return nil }
        return ClockReading(phase: .live, seconds: secondsUp(roundTime * 1000 - (now - roundStarts[i])))
    }

    /// Миллисекунды -> секунды вверх, не меньше нуля.
    private static func secondsUp(_ ms: Int) -> Int { max(0, (ms + 999) / 1000) }
}
