import Foundation

/// One round. Snapshots are taken every 4 ticks; each player's arrays are as long as
/// `ticks` (except weapon/inventory, which are lists of changes).
struct Round: Codable, Equatable {
    /// From 1, in order of play (overtime continues the numbering).
    var number: Int
    var startTick: Int
    /// `nil` if the round ended before the end of the freeze time (a surrender, for example).
    var freezeEndTick: Int?
    var endTick: Int
    var winner: Team?
    /// Snapshot ticks: `startTick`, +4, +8, ... up to `endTick`.
    var ticks: [Int]
    /// Side of every player in this round, index = `Player.index`.
    var teams: [Team?]
    /// Player data, index = `Player.index`.
    var tracks: [PlayerTrack]
    var events: RoundEvents
    var bomb: Bomb
    /// Grenades thrown in this round (by `throwTick`).
    var grenades: [Grenade]
    /// Summary of every player for the round, index = `Player.index`.
    var summary: [PlayerRound]
    /// The game's round end reason (1 explosion, 7 defuse, 8 all T killed,
    /// 9 all CT killed, 12 time ran out, 18 CT surrender). Unknown codes are passed as they are.
    var reason: Int
    /// Game time of the demo in every snapshot, milliseconds (pauses stop it). `nil` for a match
    /// parsed before stage N7b: the timer is not shown then.
    var gameTimes: [Int]?
    /// Start of the main round time (end of the freeze time) in every snapshot, milliseconds of game time.
    var roundStarts: [Int]?
    /// Length of the main round time, seconds.
    var roundTime: Int?
}

/// Snapshots of one player in one round. All the arrays are indexed like `Round.ticks`.
struct PlayerTrack: Codable, Equatable {
    /// Position in tenths of a game unit. A dead player keeps the last known position.
    var x: [Int] = []
    var y: [Int] = []
    var z: [Int] = []
    /// Tenths of a degree: yaw -1800..1800, pitch -900..900.
    var yaw: [Int] = []
    var pitch: [Int] = []
    /// 0..100, 0 means dead.
    var hp: [Int] = []
    /// Changes of the active weapon.
    var weapon: [WeaponChange] = []
    /// Money in every snapshot.
    var money: [Int] = []
    /// Inventory changes.
    var inventory: [InventoryChange] = []
    /// Spent in the buy time (`cash_spent_this_round` in the last snapshot before the freeze time ends).
    var spent: Int = 0
    /// Ammo of the active weapon in every snapshot: magazine and reserve; `-1` if unknown or the player
    /// is dead. `nil` for a match parsed before stage N7b. Grenades and knives have special values (see `docs/format.md`).
    var clip: [Int]?
    var reserve: [Int]?
}

/// `[snapshot index, weapon id]`. The id indexes `MatchModel.weapons`.
struct WeaponChange: Codable, Equatable {
    var snapshotIndex: Int
    var weaponId: Int

    init(snapshotIndex: Int, weaponId: Int) {
        self.snapshotIndex = snapshotIndex
        self.weaponId = weaponId
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        snapshotIndex = try c.decode(Int.self)
        weaponId = try c.decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(snapshotIndex)
        try c.encode(weaponId)
    }
}

/// `[snapshot index, armor, flags, [item ids]]`. Flags: bit 0 helmet, bit 1 defuse kit.
/// There is an entry in the first snapshot and at every change.
struct InventoryChange: Codable, Equatable {
    var snapshotIndex: Int
    var armor: Int
    var flags: Int
    var itemIds: [Int]

    static let helmetFlag = 1
    static let defuseKitFlag = 2

    init(snapshotIndex: Int, armor: Int, flags: Int, itemIds: [Int]) {
        self.snapshotIndex = snapshotIndex
        self.armor = armor
        self.flags = flags
        self.itemIds = itemIds
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        snapshotIndex = try c.decode(Int.self)
        armor = try c.decode(Int.self)
        flags = try c.decode(Int.self)
        itemIds = try c.decode([Int].self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(snapshotIndex)
        try c.encode(armor)
        try c.encode(flags)
        try c.encode(itemIds)
    }
}

/// Player summary for the round: counted from `events`.
struct PlayerRound: Codable, Equatable {
    var kills: Int = 0
    var deaths: Int = 0
    var assists: Int = 0
    var damage: Int = 0
    var headshots: Int = 0
    var flashAssists: Int = 0
    /// Kill, Assist, Survived or Traded (a teammate killed the killer within 5 s of the death).
    var kast: Bool = false
}
