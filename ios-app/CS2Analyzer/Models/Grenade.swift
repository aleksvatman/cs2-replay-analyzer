import Foundation

enum GrenadeKind: String, Codable, Equatable {
    case smoke
    case he
    case flash
    /// Molotov and incendiary grenade are one type and are drawn the same way.
    case fire
    case decoy
}

/// The area left by smoke or fire.
struct Area: Codable, Equatable {
    var startTick: Int
    /// `nil` if the effect did not end before the end of the round (the demo has no end event then).
    var endTick: Int?
    var x: Int
    var y: Int
    var z: Int
}

/// One thrown grenade. The trajectory has a point for every tick from `throwTick` to
/// `endTick`, so segments between the points also show the bend after a bounce off a wall.
/// The indices of `ticks` do not match `Round.ticks` (its step is 4).
struct Grenade: Codable, Equatable {
    var type: GrenadeKind
    /// `Player.index` of the thrower.
    var thrower: Int
    var throwTick: Int
    /// End of the flight: HE explosion, flash, smoke bloom, start of the fire.
    var endTick: Int
    var ticks: [Int] = []
    var x: [Int] = []
    var y: [Int] = []
    var z: [Int] = []
    /// Only for smoke and fire.
    var area: Area?
}
