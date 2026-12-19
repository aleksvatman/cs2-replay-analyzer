import Foundation

struct KillDeathCount: Equatable {
    var kills = 0
    var deaths = 0
}

/// Kills and deaths of the players by a given tick of the match (stage N7, player cards): all the earlier
/// rounds in full plus the current one up to and including the tick. The rules are those of the parser's `stats.rs`,
/// so that the total at the end of the match equals `MatchModel.stats`: any death counts (including
/// suicide and the world), a kill counts only for an enemy (team kills and suicide do not).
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
