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
        // Патроны: AK-47 в руке на снимках 0-1 (30/90, потом 28/90), с снимка 2 в руке флеш (clip 0, reserve 2 — число гранат).
        alpha.clip = [30, 28, 0, 0]
        alpha.reserve = [90, 90, 2, 2]

        var bravo = PlayerTrack()
        bravo.hp = [100, 100, 100, 0]
        bravo.weapon = [WeaponChange(snapshotIndex: 0, weaponId: 7)]
        bravo.inventory = [InventoryChange(snapshotIndex: 0, armor: 50, flags: 0, itemIds: [1, 7])]
        // USP-S: 12/24 на снимках 0-2; на снимке 3 умер (-1, -1).
        bravo.clip = [12, 12, 12, -1]
        bravo.reserve = [24, 24, 24, -1]

        // Здоровье 100 весь раунд, но по `events.kills` убит (врагом delta) на тике 1010: «последнее убийство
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
        // M4A4 с снимка 1; на снимке 2 запас неизвестен (-1) при известной обойме 10, на снимке 3 запас 0 при обойме 5.
        delta.clip = [25, 25, 10, 5]
        delta.reserve = [90, 90, -1, 0]

        var echo = PlayerTrack()
        echo.hp = [100, 100, 100, 100]

        var events = RoundEvents()
        events.kills = [Kill(tick: 1010, killer: 3, victim: 2, assister: -1, weapon: 3, flags: Kill.headshot)]

        return Round(
            number: 1, startTick: 1000, freezeEndTick: nil, endTick: 1012, winner: nil,
            ticks: [1000, 1004, 1008, 1012],
            teams: [.t, .ct, .t, .ct, nil],
            tracks: [alpha, bravo, charlie, delta, echo],
            events: events, bomb: Bomb(), grenades: [],
            summary: Array(repeating: PlayerRound(), count: 5), reason: 0
        )
    }

    /// Предыдущий раунд (номер 1, тики 100-108): стороны другие, чем в `makeRound` (alpha и charlie
    /// здесь CT, bravo и delta — T). События: alpha убил bravo (тик 104), charlie убил alpha (тик 106,
    /// свои — убийство своего), delta погиб от мира (тик 107, killer -1), echo без стороны.
    static func makeEarlierRound() -> Round {
        var events = RoundEvents()
        events.kills = [
            Kill(tick: 104, killer: 0, victim: 1, assister: -1, weapon: 3, flags: 0),
            Kill(tick: 106, killer: 2, victim: 0, assister: -1, weapon: 3, flags: 0),
            Kill(tick: 107, killer: -1, victim: 3, assister: -1, weapon: 3, flags: 0),
        ]
        var round = makeRound()
        round.number = 1
        round.startTick = 100
        round.endTick = 108
        round.ticks = [100, 104, 108]
        round.teams = [.ct, .t, .ct, .t, nil]
        round.tracks = Array(repeating: PlayerTrack(), count: 5)
        round.events = events
        return round
    }

    /// Два раунда: предыдущий (`makeEarlierRound`, номер 1) и текущий (`makeRound`, номер 2).
    static func makeTwoRoundMatch() -> MatchModel {
        var current = makeRound()
        current.number = 2
        var match = makeMatch(round: current)
        match.rounds = [makeEarlierRound(), current]
        return match
    }
}
