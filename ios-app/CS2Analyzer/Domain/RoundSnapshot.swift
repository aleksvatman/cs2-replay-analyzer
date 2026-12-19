import Foundation

/// Reads the round state at a given tick (shared by the radar and the team panels, stage N7).
/// Snapshots come every 4 ticks (`docs/format.md`), events (kills) have an exact tick.
enum RoundSnapshot {
    static let step = 4

    /// Snapshot index not later than `tick`, clamped to the bounds of the round arrays.
    static func index(atTick tick: Int, in round: Round) -> Int {
        let last = max(round.ticks.count - 1, 0)
        let offset = max(0, tick - round.startTick)
        return min(offset / step, last)
    }

    /// Whether the player has died by this tick according to `events.kills`. The last kill of a round comes at the
    /// `round_end` tick and is not visible in `hp`, so `hp == 0` alone is not enough for "dead".
    static func hasDied(playerIndex: Int, byTick tick: Int, in round: Round) -> Bool {
        round.events.kills.contains { $0.victim == playerIndex && $0.tick <= tick }
    }

    /// Health at the tick; `nil` if there is no data for the player.
    static func hp(playerIndex: Int, atTick tick: Int, in round: Round) -> Int? {
        guard round.tracks.indices.contains(playerIndex) else { return nil }
        let hp = round.tracks[playerIndex].hp
        let index = index(atTick: tick, in: round)
        return hp.indices.contains(index) ? hp[index] : nil
    }

    /// Alive: health above zero and no death by this tick in the events. No data for the tick means dead.
    static func isAlive(playerIndex: Int, atTick tick: Int, in round: Round) -> Bool {
        guard let hp = hp(playerIndex: playerIndex, atTick: tick, in: round) else { return false }
        return hp > 0 && !hasDied(playerIndex: playerIndex, byTick: tick, in: round)
    }

    /// Active weapon at the tick: the last change not later than snapshot `snapshotIndex`.
    static func activeWeaponId(_ track: PlayerTrack, atSnapshot snapshotIndex: Int) -> Int? {
        track.weapon.last { $0.snapshotIndex <= snapshotIndex }?.weaponId
    }

    /// Inventory at the tick: the last entry not later than snapshot `snapshotIndex`.
    static func inventory(_ track: PlayerTrack, atSnapshot snapshotIndex: Int) -> InventoryChange? {
        track.inventory.last { $0.snapshotIndex <= snapshotIndex }
    }
}
