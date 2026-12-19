import Foundation

/// Which team to highlight on the radar and in the panels (stage N7): the other is dimmed, not hidden.
enum TeamFilter: String, Codable, CaseIterable, Identifiable {
    case all
    case t
    case ct

    var id: String { rawValue }

    /// `nil` (the player's side in the round is unknown) passes only the "all" filter.
    func includes(_ team: Team?) -> Bool {
        switch self {
        case .all: return true
        case .t: return team == .t
        case .ct: return team == .ct
        }
    }
}

/// Radar layers and the team filter (stage N7). A pure value: what to show with the given
/// switches is decided by the `shows…` methods and not by `ReplayView`, so the rules are checked without a screen.
/// Stored in `UserDefaults` through `RadarLayersStore`.
struct RadarLayers: Codable, Equatable {
    var grenades = true
    var bomb = true
    /// Killer-victim lines on the radar (the kill feed always stays).
    var kills = true
    /// Player labels (number and name) next to the dots on the radar.
    var labels = true
    /// Team panels with health and inventory.
    var panels = true
    var team: TeamFilter = .all

    static let `default` = RadarLayers()

    init() {}

    /// Missing keys get default values: a layer added in a new version of the app does not
    /// reset the other saved settings. A value of a wrong type is a decoding error
    /// (`RadarLayersStore` then returns the default settings as a whole).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grenades = try c.decodeIfPresent(Bool.self, forKey: .grenades) ?? true
        bomb = try c.decodeIfPresent(Bool.self, forKey: .bomb) ?? true
        kills = try c.decodeIfPresent(Bool.self, forKey: .kills) ?? true
        labels = try c.decodeIfPresent(Bool.self, forKey: .labels) ?? true
        panels = try c.decodeIfPresent(Bool.self, forKey: .panels) ?? true
        team = try c.decodeIfPresent(TeamFilter.self, forKey: .team) ?? .all
    }

    // MARK: - What to show

    /// Opacity of a team not chosen in the filter: barely noticeable but visible (stage N7).
    static let dimmedOpacity = 0.18

    /// 1 if the team passes the filter, otherwise `dimmedOpacity`. The filter hides nothing, it only
    /// dims: the information about the other team stays on the radar and in the panels.
    func opacity(forTeam playerTeam: Team?) -> Double {
        team.includes(playerTeam) ? 1 : Self.dimmedOpacity
    }

    /// Player dot (with the label and the view direction): `nil` means do not draw (no side in the round),
    /// otherwise the opacity by the team filter.
    func playerOpacity(team playerTeam: Team?) -> Double? {
        playerTeam == nil ? nil : opacity(forTeam: playerTeam)
    }

    /// Grenade: `nil` means the layer is off, otherwise the opacity by the thrower's team.
    func grenadeOpacity(throwerTeam: Team?) -> Double? {
        grenades ? opacity(forTeam: throwerTeam) : nil
    }

    /// Kill line: `nil` means the layer is off, otherwise it is bright if the team of at least one
    /// of the two is chosen (or kills between the teams would almost vanish under the filter).
    func killOpacity(killerTeam: Team?, victimTeam: Team?) -> Double? {
        guard kills else { return nil }
        return max(opacity(forTeam: killerTeam), opacity(forTeam: victimTeam))
    }

    func showsBomb() -> Bool { bomb }

    func showsLabels() -> Bool { labels }

    /// Team panel: `nil` means the panels are off, otherwise the opacity by the filter.
    func panelOpacity(for panelTeam: Team) -> Double? {
        panels ? opacity(forTeam: panelTeam) : nil
    }
}
