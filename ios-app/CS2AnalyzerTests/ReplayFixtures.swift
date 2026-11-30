import Foundation
@testable import CS2Analyzer

/// Маленький матч, собранный вручную для тестов панелей и снимков раунда (этап N7): ожидаемые
/// значения в тестах считаются по этим данным от руки, а не вычисляются тем же кодом.
///
/// Раунд: тики снимков 1000, 1004, 1008, 1012 (индексы 0-3), конец 1012.
/// Игроки: 0 alpha (T), 1 bravo (CT), 2 charlie (T), 3 delta (CT), 4 echo (стороны нет).
enum ReplayFixtures {
    // Словарь предметов: индекс -> название (как в `MatchModel.weapons`).
    static let weapons = [
        "C4 Explosive",            // 0
        "knife",                   // 1
        "Glock-18",                // 2
        "AK-47",                   // 3
        "Flashbang",               // 4
        "Smoke Grenade",           // 5
        "High Explosive Grenade",  // 6
        "USP-S",                   // 7
        "M4A4",                    // 8
    ]

    static func makeMatch(round: Round = makeRound()) -> MatchModel {
        MatchModel(
            schemaVersion: supportedSchemaVersion, map: "de_mirage", tickRate: 64,
            players: [
                Player(index: 0, steamId: 1, name: "alpha", finalTeam: .t),
                Player(index: 1, steamId: 2, name: "bravo", finalTeam: .ct),
                Player(index: 2, steamId: 3, name: "charlie", finalTeam: .t),
                Player(index: 3, steamId: 4, name: "delta", finalTeam: .ct),
                Player(index: 4, steamId: 5, name: "echo", finalTeam: nil),
            ],
            weapons: weapons, rounds: [round], stats: Stats()
        )
    }

    static func makeRound() -> Round {
        var alpha = PlayerTrack()
        alpha.hp = [100, 100, 60, 60]
        alpha.weapon = [WeaponChange(snapshotIndex: 0, weaponId: 3), WeaponChange(snapshotIndex: 2, weaponId: 4)]
        alpha.inventory = [
            InventoryChange(snapshotIndex: 0, armor: 100, flags: InventoryChange.helmetFlag, itemIds: [0, 1, 2, 3]),
            InventoryChange(snapshotIndex: 2, armor: 100, flags: InventoryChange.helmetFlag, itemIds: [0, 1, 2, 3, 4, 4, 5]),
        ]
        alpha.money = [800, 800, 800, 800]

        var bravo = PlayerTrack()
        bravo.hp = [100, 100, 100, 0]
        bravo.weapon = [WeaponChange(snapshotIndex: 0, weaponId: 7)]
        bravo.inventory = [InventoryChange(snapshotIndex: 0, armor: 50, flags: 0, itemIds: [1, 7])]

        // Здоровье 100 весь раунд, но по `events.kills` убит на тике 1010: «последнее убийство
        // раунда в hp не видно» (`CLAUDE.md`, особенности данных).
        var charlie = PlayerTrack()
        charlie.hp = [100, 100, 100, 100]

        var delta = PlayerTrack()
        delta.hp = [100, 90, 80, 70]
        delta.weapon = [WeaponChange(snapshotIndex: 1, weaponId: 8)]
        delta.inventory = [
            InventoryChange(
                snapshotIndex: 0, armor: 100,
                flags: InventoryChange.helmetFlag | InventoryChange.defuseKitFlag, itemIds: [1, 8]
            )
        ]
        delta.money = [3000, 2900, 2900, 2900]

        var echo = PlayerTrack()
        echo.hp = [100, 100, 100, 100]

        var events = RoundEvents()
        events.kills = [Kill(tick: 1010, killer: 0, victim: 2, assister: -1, weapon: 3, flags: Kill.headshot)]

        return Round(
            number: 1, startTick: 1000, freezeEndTick: nil, endTick: 1012, winner: nil,
            ticks: [1000, 1004, 1008, 1012],
            teams: [.t, .ct, .t, .ct, nil],
            tracks: [alpha, bravo, charlie, delta, echo],
            events: events, bomb: Bomb(), grenades: [],
            summary: Array(repeating: PlayerRound(), count: 5), reason: 0
        )
    }
}
