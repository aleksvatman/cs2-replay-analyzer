import Foundation

/// Type of an inventory item by its name in `MatchModel.weapons` (`AK-47`, `Smoke Grenade`;
/// the dictionary also has the game's internal names like `ak47`, see `WeaponNames`).
enum InventoryItemKind: Equatable {
    case primary
    case pistol
    case knife
    case grenade(GrenadeKind)
    case bomb
    /// The Zeus and other things that are neither a weapon nor a grenade.
    case equipment
    case unknown

    private static let pistols: Set<String> = [
        "glock-18", "usp-s", "p2000", "p250", "five-seven", "tec-9", "cz75-auto", "desert eagle",
        "r8 revolver", "dual berettas",
        "glock", "usp_silencer", "hkp2000", "fiveseven", "tec9", "cz75a", "deagle", "revolver", "elite",
    ]

    private static let grenades: [String: GrenadeKind] = [
        "high explosive grenade": .he, "hegrenade": .he,
        "smoke grenade": .smoke, "smokegrenade": .smoke,
        "flashbang": .flash,
        "molotov": .fire, "incendiary grenade": .fire, "incgrenade": .fire, "inferno": .fire,
        "decoy grenade": .decoy, "decoy": .decoy,
    ]

    /// SF Symbol of the item in the panel: the same ones as in the kill feed (`WeaponNames.Icon`), but by
    /// item type: inventory names are readable (`AK-47`), and the icon table knows the internal ones (`ak47`).
    var symbolName: String {
        switch self {
        case .primary, .pistol: return WeaponNames.Icon.gun.rawValue
        case .knife: return WeaponNames.Icon.knife.rawValue
        case .grenade: return WeaponNames.Icon.grenade.rawValue
        case .bomb: return "bolt.square.fill"
        case .equipment: return WeaponNames.Icon.gun.rawValue
        case .unknown: return WeaponNames.Icon.unknown.rawValue
        }
    }

    static func kind(ofItemNamed name: String) -> InventoryItemKind {
        let n = name.lowercased()
        if n.isEmpty || n == "unknown" { return .unknown }
        if let grenade = grenades[n] { return .grenade(grenade) }
        if n == "c4 explosive" || n == "c4" { return .bomb }
        if n.contains("knife") || n.contains("bayonet") || n.contains("karambit") || n.contains("dagger") {
            return .knife
        }
        if pistols.contains(n) { return .pistol }
        if n.contains("zeus") || n == "taser" { return .equipment }
        return .primary
    }
}
