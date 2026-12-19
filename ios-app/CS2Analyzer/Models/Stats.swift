import Foundation

/// Player statistics for the match (parser stage 7a).
struct Stats: Codable, Equatable {
    var perPlayer: [PlayerStats] = []
}

/// Match totals of `player` (index = `Player.index`). They do not depend on weapon names.
struct PlayerStats: Codable, Equatable {
    var player: Int
    /// Rounds where the player had a side (someone who left does not count the rounds after that).
    var rounds: Int
    var kills: Int
    var deaths: Int
    var assists: Int
    /// Team kills, kept apart and not included in `kills`.
    var teamKills: Int
    /// Damage to enemies: teammates, self and world do not count, capped by the victim's remaining health.
    var damage: Int
    var headshots: Int
    /// Share of headshot kills, per cent with one decimal (0 without kills).
    var hsPercent: Double
    /// `damage / rounds`, one decimal.
    var adr: Double
    /// Share of rounds with a Kill, Assist, Survival or Trade, one decimal.
    var kastPercent: Double
    /// Flash assists: kills with the `Kill.flashAssist` flag, enemies only.
    var flashAssists: Int
    /// How many times the player blinded enemies (teammates and self do not count).
    var enemiesBlinded: Int
    /// Total time enemies were blind, milliseconds.
    var enemyBlindMs: UInt64
}
