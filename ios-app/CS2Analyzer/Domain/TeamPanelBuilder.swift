import Foundation

struct GrenadeCount: Equatable {
    let kind: GrenadeKind
    let count: Int
}

/// Row of a team panel (stage N7): name, health and inventory instead of the player's role (as in the
/// broadcast reference).
struct TeamPanelRow: Equatable, Identifiable {
    var id: Int { playerIndex }
    /// Number 1-5 in the team in this round; the same number is drawn in the dot on the radar.
    let slot: Int
    let playerIndex: Int
    let name: String
    let isAlive: Bool
    /// 0 for a dead player.
    let hp: Int
    /// Readable names; `nil` for a dead player or if there is no such item.
    let activeWeapon: String?
    let primary: String?
    let pistol: String?
    let grenades: [GrenadeCount]
    let hasBomb: Bool
    let armor: Int
    let hasHelmet: Bool
    let hasDefuseKit: Bool
    let money: Int?
    /// Kills and deaths of the match by this tick (`KillTally`).
    let kills: Int
    let deaths: Int
    /// Ammo of the active weapon; `nil` if it is not a firearm, the player is dead or there is no data.
    var ammo: Ammo? = nil
}

/// Ammo: in the magazine and in reserve.
struct Ammo: Equatable {
    let clip: Int
    let reserve: Int
}

struct TeamPanel: Equatable {
    let team: Team
    let rows: [TeamPanelRow]
}

/// Builds the team panels for a given tick. A pure function of the round data: no screen, no clock.
enum TeamPanelBuilder {
    /// Order of grenades in the row: as on the radar (flash, smoke, HE, fire, decoy).
    private static let grenadeOrder: [GrenadeKind] = [.flash, .smoke, .he, .fire, .decoy]

    /// Player number in the team in this round (by ascending `Player.index`); players without a side
    /// in the round get no number.
    static func slots(match: MatchModel, round: Round) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var next: [Team: Int] = [.t: 1, .ct: 1]
        for player in match.players.sorted(by: { $0.index < $1.index }) {
            guard round.teams.indices.contains(player.index), let team = round.teams[player.index] else { continue }
            result[player.index] = next[team]!
            next[team]! += 1
        }
        return result
    }

    /// Two panels: CT, then T. A team without players in the round gives a panel with an empty list.
    static func panels(match: MatchModel, round: Round, tick: Int) -> [TeamPanel] {
        let slots = slots(match: match, round: round)
        let tally = KillTally.tally(match: match, round: round, tick: tick)
        return [Team.ct, Team.t].map { team in
            let rows = match.players
                .sorted { $0.index < $1.index }
                .compactMap { player -> TeamPanelRow? in
                    guard round.teams.indices.contains(player.index), round.teams[player.index] == team,
                          let slot = slots[player.index] else { return nil }
                    return row(
                        player: player, slot: slot, match: match, round: round, tick: tick,
                        count: tally[player.index] ?? KillDeathCount()
                    )
                }
            return TeamPanel(team: team, rows: rows)
        }
    }

    private static func row(
        player: Player, slot: Int, match: MatchModel, round: Round, tick: Int, count: KillDeathCount
    ) -> TeamPanelRow {
        let alive = RoundSnapshot.isAlive(playerIndex: player.index, atTick: tick, in: round)
        let track = round.tracks.indices.contains(player.index) ? round.tracks[player.index] : PlayerTrack()
        let index = RoundSnapshot.index(atTick: tick, in: round)
        let money = track.money.indices.contains(index) ? track.money[index] : nil

        guard alive else {
            // Dead: the inventory was dropped, there is nothing to show (the row is drawn dimmed).
            return TeamPanelRow(
                slot: slot, playerIndex: player.index, name: player.name, isAlive: false, hp: 0,
                activeWeapon: nil, primary: nil, pistol: nil, grenades: [], hasBomb: false,
                armor: 0, hasHelmet: false, hasDefuseKit: false, money: money,
                kills: count.kills, deaths: count.deaths
            )
        }

        func name(ofItem id: Int) -> String? {
            match.weapons.indices.contains(id) ? match.weapons[id] : nil
        }

        let items = (RoundSnapshot.inventory(track, atSnapshot: index)?.itemIds ?? []).compactMap(name(ofItem:))
        var primary: String?
        var pistol: String?
        var hasBomb = false
        var counts: [GrenadeKind: Int] = [:]
        for item in items {
            switch InventoryItemKind.kind(ofItemNamed: item) {
            case .primary: primary = primary ?? item
            case .pistol: pistol = pistol ?? item
            case .grenade(let kind): counts[kind, default: 0] += 1
            case .bomb: hasBomb = true
            case .knife, .equipment, .unknown: break
            }
        }
        let inventory = RoundSnapshot.inventory(track, atSnapshot: index)
        let active = RoundSnapshot.activeWeaponId(track, atSnapshot: index).flatMap(name(ofItem:))
        // Ammo makes sense only for firearms: for a grenade `reserve` is the number
        // of such grenades, for a knife the values mean nothing (`docs/format.md`).
        var ammo: Ammo?
        if let active, track.clip?.indices.contains(index) == true, track.reserve?.indices.contains(index) == true {
            switch InventoryItemKind.kind(ofItemNamed: active) {
            case .primary, .pistol:
                let clip = track.clip![index], reserve = track.reserve![index]
                if clip >= 0, reserve >= 0 { ammo = Ammo(clip: clip, reserve: reserve) }
            case .grenade, .bomb, .knife, .equipment, .unknown: break
            }
        }

        return TeamPanelRow(
            slot: slot, playerIndex: player.index, name: player.name, isAlive: true,
            hp: RoundSnapshot.hp(playerIndex: player.index, atTick: tick, in: round) ?? 0,
            activeWeapon: active.map(WeaponNames.displayName),
            primary: primary.map(WeaponNames.displayName),
            pistol: pistol.map(WeaponNames.displayName),
            grenades: grenadeOrder.compactMap { kind in counts[kind].map { GrenadeCount(kind: kind, count: $0) } },
            hasBomb: hasBomb,
            armor: inventory?.armor ?? 0,
            hasHelmet: (inventory?.flags ?? 0) & InventoryChange.helmetFlag != 0,
            hasDefuseKit: (inventory?.flags ?? 0) & InventoryChange.defuseKitFlag != 0,
            money: money,
            kills: count.kills, deaths: count.deaths,
            ammo: ammo
        )
    }
}
