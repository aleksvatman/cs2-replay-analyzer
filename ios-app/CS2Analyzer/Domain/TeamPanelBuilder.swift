import Foundation

struct GrenadeCount: Equatable {
    let kind: GrenadeKind
    let count: Int
}

/// Строка панели команды (этап N7): ник, здоровье и инвентарь вместо роли игрока (как в референсе
/// трансляции).
struct TeamPanelRow: Equatable, Identifiable {
    var id: Int { playerIndex }
    /// Номер 1-5 в своей команде в этом раунде; тот же номер рисуется у точки на радаре.
    let slot: Int
    let playerIndex: Int
    let name: String
    let isAlive: Bool
    /// 0 у мёртвого.
    let hp: Int
    /// Читаемые названия; `nil` у мёртвого игрока или если предмета нет.
    let activeWeapon: String?
    let primary: String?
    let pistol: String?
    let grenades: [GrenadeCount]
    let hasBomb: Bool
    let armor: Int
    let hasHelmet: Bool
    let hasDefuseKit: Bool
    let money: Int?
    /// Убийства и смерти за матч к этому тику (`KillTally`).
    let kills: Int
    let deaths: Int
    /// Патроны активного оружия; `nil`, если в руке не стрелковое оружие, игрок мёртв или данных нет.
    var ammo: Ammo? = nil
}

/// Патроны: в обойме и запас для перезарядки.
struct Ammo: Equatable {
    let clip: Int
    let reserve: Int
}

struct TeamPanel: Equatable {
    let team: Team
    let rows: [TeamPanelRow]
}

/// Собирает панели команд на заданный тик. Чистая функция данных раунда: ни экрана, ни часов.
enum TeamPanelBuilder {
    /// Порядок гранат в строке: как на радаре (флеш, дым, HE, огонь, муляж).
    private static let grenadeOrder: [GrenadeKind] = [.flash, .smoke, .he, .fire, .decoy]

    /// Номер игрока в своей команде в раунде (по возрастанию `Player.index`); игроки без стороны
    /// в раунде номера не получают.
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

    /// Две панели: CT, затем T. Команда без игроков в раунде даёт панель с пустым списком.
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
            // Мёртвый: инвентарь выпал, показывать нечего (строка рисуется приглушённой).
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
        // Патроны есть смысл показывать только у стрелкового оружия: у гранаты `reserve` — число
        // таких гранат, у ножа значения не имеют смысла (`docs/format.md`).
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
