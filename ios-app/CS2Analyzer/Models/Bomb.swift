import Foundation

enum BombEnd: String, Codable, Equatable {
    case exploded
    case defused
}

/// Bomb of one round. The plant and end fields are `nil` if it did not happen.
struct Bomb: Codable, Equatable {
    var plantTick: Int?
    var x: Int?
    var y: Int?
    var z: Int?
    var planter: Int?
    var endTick: Int?
    var endType: BombEnd?
    var defuser: Int?
    /// Who holds the bomb before the plant: `[snapshot index, player]`, player `-1` means it is on the ground.
    var carrier: [BombCarrier] = []
    /// Bomb position in every snapshot from the start of the round to the plant (a prefix of `Round.ticks`).
    var trackX: [Int] = []
    var trackY: [Int] = []
    var trackZ: [Int] = []
    /// Bomb drops and pickups.
    var drops: [BombSpot] = []
    var pickups: [BombSpot] = []
    /// Game time of the planted bomb's explosion, milliseconds; `nil` if it was not planted or there is no data.
    var blowTime: Int?
}

/// `[snapshot index, player]`.
struct BombCarrier: Codable, Equatable {
    var snapshotIndex: Int
    var player: Int

    init(snapshotIndex: Int, player: Int) {
        self.snapshotIndex = snapshotIndex
        self.player = player
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        snapshotIndex = try c.decode(Int.self)
        player = try c.decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(snapshotIndex)
        try c.encode(player)
    }
}

/// `[tick, player, x, y, z]`: the player's position in the nearest snapshot.
struct BombSpot: Codable, Equatable {
    var tick: Int
    var player: Int
    var x: Int
    var y: Int
    var z: Int

    init(tick: Int, player: Int, x: Int, y: Int, z: Int) {
        self.tick = tick
        self.player = player
        self.x = x
        self.y = y
        self.z = z
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        tick = try c.decode(Int.self)
        player = try c.decode(Int.self)
        x = try c.decode(Int.self)
        y = try c.decode(Int.self)
        z = try c.decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(tick)
        try c.encode(player)
        try c.encode(x)
        try c.encode(y)
        try c.encode(z)
    }
}
