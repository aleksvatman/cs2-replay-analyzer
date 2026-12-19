import Foundation

/// Column of the team tables on the map and round screens.
enum ScoreboardColumn: Hashable {
    case openingDuels
    case multiKills
    case kast
    case clutches
    case kills
    case assists
    case deaths
    case adr
    case damage
}

/// Text of one cell. `short` is for narrow windows, where the numbers in brackets do not fit.
struct ScoreboardCell: Equatable {
    var text: String
    var short: String

    init(_ text: String, short: String? = nil) {
        self.text = text
        self.short = short ?? text
    }
}

struct ScoreboardRow: Identifiable, Equatable {
    /// `Player.index`.
    let id: Int
    let name: String
    let cells: [ScoreboardColumn: ScoreboardCell]
}

/// One team: players are sorted by kills, then by damage.
struct ScoreboardTable: Identifiable, Equatable {
    let team: Team
    let title: String
    /// All the columns and the ones that stay when the window is narrow.
    let columns: [ScoreboardColumn]
    let compactColumns: [ScoreboardColumn]
    let rows: [ScoreboardRow]

    var id: Team { team }
}

/// What happened in one round, counted from its kills. Everything else in the tables comes ready from
/// the parser (`MatchModel.stats`, `Round.summary`).
struct RoundHighlights: Equatable {
    /// First kill of an enemy in the round.
    var openingKiller: Int?
    var openingVictim: Int?
    /// Deaths avenged by a teammate in time, by player.
    var tradedDeaths: [Int: Int] = [:]
    /// The player who won the round as the last one alive, and how many enemies were alive at that moment.
    var clutchPlayer: Int?
    var clutchEnemies = 0

    /// Same window as for KAST in `parser-core/src/stats.rs`.
    static let tradeSeconds = 5

    init(round: Round, tickRate: Int) {
        func side(_ player: Int) -> Team? {
            round.teams.indices.contains(player) ? round.teams[player] : nil
        }
        // Unknown sides count as enemies, like in the parser.
        func sameTeam(_ a: Int, _ b: Int) -> Bool { side(a) != nil && side(a) == side(b) }
        let kills = round.events.kills

        // Kills after the end of the round (exit frags) do not open it.
        if let first = kills.first(where: {
            $0.tick <= round.endTick && $0.killer >= 0 && $0.killer != $0.victim && !sameTeam($0.killer, $0.victim)
        }) {
            openingKiller = first.killer
            openingVictim = first.victim
        }

        let window = Self.tradeSeconds * tickRate
        for death in kills where death.killer >= 0 {
            let traded = kills.contains {
                $0.victim == death.killer && $0.tick >= death.tick && $0.tick - death.tick <= window
                    && $0.killer >= 0 && $0.killer != death.victim && sameTeam($0.killer, death.victim)
            }
            if traded { tradedDeaths[death.victim, default: 0] += 1 }
        }

        guard let winner = round.winner else { return }
        var winners = Set(round.teams.indices.filter { round.teams[$0] == winner })
        var losers = Set(round.teams.indices.filter { round.teams[$0] != nil && round.teams[$0] != winner })
        guard winners.count > 1 else { return }
        // A death on the very tick the round ends (for example, in the bomb explosion) leaves nothing to win alone.
        for kill in kills where kill.tick < round.endTick {
            winners.remove(kill.victim)
            losers.remove(kill.victim)
            if winners.count == 1, let last = winners.first, !losers.isEmpty {
                clutchPlayer = last
                clutchEnemies = losers.count
                return
            }
        }
    }
}

enum Scoreboard {
    /// Tables of the whole match, teams are named by the side they started on.
    static func match(_ match: MatchModel) -> [ScoreboardTable] {
        let startingSides = startingSides(of: match)
        var openingWon: [Int: Int] = [:]
        var openingLost: [Int: Int] = [:]
        var multiKills: [Int: Int] = [:]
        var clutches: [Int: Int] = [:]
        var traded: [Int: Int] = [:]
        for round in match.rounds {
            let highlights = RoundHighlights(round: round, tickRate: match.tickRate)
            if let player = highlights.openingKiller { openingWon[player, default: 0] += 1 }
            if let player = highlights.openingVictim { openingLost[player, default: 0] += 1 }
            if let player = highlights.clutchPlayer { clutches[player, default: 0] += 1 }
            traded.merge(highlights.tradedDeaths, uniquingKeysWith: +)
            for (player, summary) in round.summary.enumerated() where summary.kills >= 2 {
                multiKills[player, default: 0] += 1
            }
        }

        let sorted = match.stats.perPlayer.sorted { ($0.kills, $0.damage) > ($1.kills, $1.damage) }
        return [Team.t, .ct].map { team in
            ScoreboardTable(
                team: team,
                title: "Started as \(team.label)",
                columns: [.openingDuels, .multiKills, .kast, .clutches, .kills, .assists, .deaths, .adr],
                compactColumns: [.kast, .kills, .assists, .deaths, .adr],
                rows: sorted.filter { startingSides[$0.player] == team }.map { stats in
                    let player = stats.player
                    return ScoreboardRow(id: player, name: match.playerName(player) ?? "#\(player)", cells: [
                        .openingDuels: ScoreboardCell("\(openingWon[player] ?? 0) : \(openingLost[player] ?? 0)"),
                        .multiKills: ScoreboardCell("\(multiKills[player] ?? 0)"),
                        .kast: ScoreboardCell(
                            String(format: "%.1f%%", stats.kastPercent), short: String(format: "%.0f%%", stats.kastPercent)
                        ),
                        .clutches: ScoreboardCell("\(clutches[player] ?? 0)"),
                        .kills: ScoreboardCell("\(stats.kills) (\(stats.headshots))", short: "\(stats.kills)"),
                        .assists: ScoreboardCell("\(stats.assists) (\(stats.flashAssists))", short: "\(stats.assists)"),
                        .deaths: ScoreboardCell("\(stats.deaths) (\(traded[player] ?? 0))", short: "\(stats.deaths)"),
                        .adr: ScoreboardCell(String(format: "%.1f", stats.adr)),
                    ])
                }
            )
        }
    }

    /// Tables of one round, teams are the sides of this round. Players without a side did not take part.
    static func round(_ round: Round, in match: MatchModel) -> [ScoreboardTable] {
        let highlights = RoundHighlights(round: round, tickRate: match.tickRate)
        func summary(_ player: Int) -> PlayerRound {
            round.summary.indices.contains(player) ? round.summary[player] : PlayerRound()
        }
        let sorted = match.players.sorted {
            let (a, b) = (summary($0.index), summary($1.index))
            return (a.kills, a.damage) > (b.kills, b.damage)
        }
        return [Team.t, .ct].map { team in
            ScoreboardTable(
                team: team,
                title: team.label,
                columns: [.openingDuels, .kast, .clutches, .kills, .assists, .deaths, .damage],
                compactColumns: [.kast, .kills, .assists, .deaths, .damage],
                rows: sorted.filter { round.teams.indices.contains($0.index) && round.teams[$0.index] == team }.map { player in
                    let stats = summary(player.index)
                    let won = highlights.openingKiller == player.index ? 1 : 0
                    let lost = highlights.openingVictim == player.index ? 1 : 0
                    return ScoreboardRow(id: player.index, name: player.name, cells: [
                        .openingDuels: ScoreboardCell(won + lost > 0 ? "\(won) : \(lost)" : "–"),
                        .kast: ScoreboardCell(stats.kast ? "✓" : "–"),
                        .clutches: ScoreboardCell(
                            highlights.clutchPlayer == player.index ? "1v\(highlights.clutchEnemies)" : "–"
                        ),
                        .kills: ScoreboardCell("\(stats.kills) (\(stats.headshots))", short: "\(stats.kills)"),
                        .assists: ScoreboardCell("\(stats.assists) (\(stats.flashAssists))", short: "\(stats.assists)"),
                        .deaths: ScoreboardCell(
                            "\(stats.deaths) (\(highlights.tradedDeaths[player.index] ?? 0))", short: "\(stats.deaths)"
                        ),
                        .damage: ScoreboardCell("\(stats.damage)"),
                    ])
                }
            )
        }
    }

    /// The side each player's team had in the first round. Players who join later are matched through the
    /// players already known: they tell whether the teams have swapped sides by that round.
    static func startingSides(of match: MatchModel) -> [Int: Team] {
        var result: [Int: Team] = [:]
        for round in match.rounds {
            let present = round.teams.enumerated().compactMap { player, side in side.map { (player, $0) } }
            let known = present.filter { result[$0.0] != nil }
            let swapped = known.filter { result[$0.0] != $0.1 }.count * 2 > known.count
            for (player, side) in present where result[player] == nil {
                result[player] = swapped ? (side == .t ? .ct : .t) : side
            }
        }
        return result
    }
}
