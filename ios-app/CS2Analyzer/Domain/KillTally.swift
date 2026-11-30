import Foundation

struct KillDeathCount: Equatable {
    var kills = 0
    var deaths = 0
}

/// Убийства и смерти игроков за матч к заданному тику (этап N7, карточки игроков): все раунды до
/// текущего целиком плюс текущий до тика включительно. Правила те же, что у `stats.rs` парсера, чтобы
/// итог на конец матча совпадал с `MatchModel.stats`: смерть засчитывается любая (в том числе
/// самоубийство и от мира), убийство — только врага (убийство своего и самоубийство не в счёт).
enum KillTally {
    static func tally(match: MatchModel, round: Round, tick: Int) -> [Int: KillDeathCount] {
        var result: [Int: KillDeathCount] = [:]
        for earlier in match.rounds where earlier.number < round.number {
            add(round: earlier, upToTick: Int.max, to: &result)
        }
        add(round: round, upToTick: tick, to: &result)
        return result
    }

    private static func add(round: Round, upToTick limit: Int, to result: inout [Int: KillDeathCount]) {
        func team(_ player: Int) -> Team? {
            round.teams.indices.contains(player) ? round.teams[player] : nil
        }
        for kill in round.events.kills where kill.tick <= limit {
            guard kill.victim >= 0 else { continue }
            result[kill.victim, default: KillDeathCount()].deaths += 1
            guard kill.killer >= 0, kill.killer != kill.victim else { continue }
            let sameTeam = team(kill.killer) != nil && team(kill.killer) == team(kill.victim)
            if !sameTeam { result[kill.killer, default: KillDeathCount()].kills += 1 }
        }
    }
}
