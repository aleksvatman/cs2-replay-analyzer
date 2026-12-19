import Foundation

/// Internal weapon names in events (`ak47`) and names in the inventory/`weapons` dictionary
/// (`AK-47`) are different entries (`CLAUDE.md`, known data quirks). This table
/// gives a readable name and an icon by the internal event name; for a name from the
/// inventory (already readable) `displayName` returns it almost as it is.
enum WeaponNames {
    /// SF Symbols: the system set has no exact weapon silhouettes; all the firearm
    /// categories share one crosshair icon, so that pistols in the kill feed do not stand out
    /// as "just a circle" among the other weapons.
    enum Icon: String {
        case gun = "scope"
        case grenade = "aqi.medium"
        case knife = "wrench.and.screwdriver.fill"
        case world = "bolt.fill"
        case unknown = "questionmark.circle"
    }

    private struct Entry {
        let display: String
        let icon: Icon
    }

    private static let table: [String: Entry] = [
        // Pistols
        "glock": Entry(display: "Glock-18", icon: .gun),
        "usp_silencer": Entry(display: "USP-S", icon: .gun),
        "hkp2000": Entry(display: "P2000", icon: .gun),
        "p250": Entry(display: "P250", icon: .gun),
        "fiveseven": Entry(display: "Five-SeveN", icon: .gun),
        "cz75a": Entry(display: "CZ75-Auto", icon: .gun),
        "tec9": Entry(display: "Tec-9", icon: .gun),
        "elite": Entry(display: "Dual Berettas", icon: .gun),
        "deagle": Entry(display: "Desert Eagle", icon: .gun),
        "revolver": Entry(display: "R8 Revolver", icon: .gun),
        // Submachine guns
        "mac10": Entry(display: "MAC-10", icon: .gun),
        "mp9": Entry(display: "MP9", icon: .gun),
        "mp7": Entry(display: "MP7", icon: .gun),
        "mp5sd": Entry(display: "MP5-SD", icon: .gun),
        "ump45": Entry(display: "UMP-45", icon: .gun),
        "p90": Entry(display: "P90", icon: .gun),
        "bizon": Entry(display: "PP-Bizon", icon: .gun),
        // Shotguns
        "nova": Entry(display: "Nova", icon: .gun),
        "xm1014": Entry(display: "XM1014", icon: .gun),
        "sawedoff": Entry(display: "Sawed-Off", icon: .gun),
        "mag7": Entry(display: "MAG-7", icon: .gun),
        // Machine guns and heavy
        "m249": Entry(display: "M249", icon: .gun),
        "negev": Entry(display: "Negev", icon: .gun),
        // Assault rifles
        "ak47": Entry(display: "AK-47", icon: .gun),
        "m4a1": Entry(display: "M4A4", icon: .gun),
        "m4a1_silencer": Entry(display: "M4A1-S", icon: .gun),
        "famas": Entry(display: "FAMAS", icon: .gun),
        "galilar": Entry(display: "Galil AR", icon: .gun),
        "sg556": Entry(display: "SG 553", icon: .gun),
        "aug": Entry(display: "AUG", icon: .gun),
        // Sniper rifles
        "awp": Entry(display: "AWP", icon: .gun),
        "ssg08": Entry(display: "SSG 08", icon: .gun),
        "scar20": Entry(display: "SCAR-20", icon: .gun),
        "g3sg1": Entry(display: "G3SG1", icon: .gun),
        // Grenades
        "hegrenade": Entry(display: "HE Grenade", icon: .grenade),
        "flashbang": Entry(display: "Flashbang", icon: .grenade),
        "smokegrenade": Entry(display: "Smoke Grenade", icon: .grenade),
        "molotov": Entry(display: "Molotov", icon: .grenade),
        "incgrenade": Entry(display: "Incendiary Grenade", icon: .grenade),
        "decoy": Entry(display: "Decoy Grenade", icon: .grenade),
        // Melee and other
        "knife": Entry(display: "Knife", icon: .knife),
        "taser": Entry(display: "Zeus x27", icon: .gun),
        "c4": Entry(display: "C4", icon: .grenade),
        // Not a player's weapon
        "world": Entry(display: "World (fall, explosion)", icon: .world),
    ]

    /// Readable name by the internal event name (`ak47`) or by the name from the
    /// inventory/`MatchModel.weapons` (`AK-47`, already readable, returned as it is
    /// if it is not in the event table).
    static func displayName(_ rawName: String) -> String {
        table[rawName]?.display ?? rawName
    }

    static func icon(_ rawName: String) -> Icon {
        table[rawName]?.icon ?? .unknown
    }
}
