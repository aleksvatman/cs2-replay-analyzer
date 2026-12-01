import XCTest
@testable import CS2Analyzer

/// Панели команд на заданный тик (этап N7). Данные — `ReplayFixtures`, ожидания посчитаны от руки
/// по ним (комментарии у каждого теста).
final class TeamPanelBuilderTests: XCTestCase {
    private let match = ReplayFixtures.makeMatch()

    private func panels(atTick tick: Int, match: MatchModel? = nil) -> (ct: TeamPanel, t: TeamPanel) {
        let match = match ?? self.match
        let result = TeamPanelBuilder.panels(match: match, round: match.rounds[0], tick: tick)
        XCTAssertEqual(result.map(\.team), [.ct, .t], "порядок панелей: CT, затем T")
        return (result[0], result[1])
    }

    private func row(_ panel: TeamPanel, _ name: String, file: StaticString = #filePath, line: UInt = #line) -> TeamPanelRow {
        guard let row = panel.rows.first(where: { $0.name == name }) else {
            XCTFail("нет строки «\(name)»", file: file, line: line)
            return panel.rows[0]
        }
        return row
    }

    // ---- состав и номера ---------------------------------------------------------------------------

    func testSlotsAreNumberedWithinEachTeamByPlayerIndex() {
        let slots = TeamPanelBuilder.slots(match: match, round: match.rounds[0])
        // T: alpha(0) -> 1, charlie(2) -> 2; CT: bravo(1) -> 1, delta(3) -> 2; echo без стороны.
        XCTAssertEqual(slots, [0: 1, 2: 2, 1: 1, 3: 2])
    }

    func testPanelsHoldTheRightPlayersInIndexOrder() {
        let (ct, t) = panels(atTick: 1000)
        XCTAssertEqual(ct.rows.map(\.name), ["bravo", "delta"])
        XCTAssertEqual(ct.rows.map(\.slot), [1, 2])
        XCTAssertEqual(t.rows.map(\.name), ["alpha", "charlie"])
        XCTAssertEqual(t.rows.map(\.slot), [1, 2])
        XCTAssertFalse((ct.rows + t.rows).contains { $0.name == "echo" }, "игрок без стороны не в панелях")
    }

    func testSidesAreTakenFromTheRoundNotFromTheFinalTeam() {
        var swapped = match
        swapped.rounds[0].teams = [.ct, .t, .ct, .t, nil] // стороны поменялись (полувремя)
        let (ct, t) = panels(atTick: 1000, match: swapped)
        XCTAssertEqual(ct.rows.map(\.name), ["alpha", "charlie"], "в `finalTeam` они T, но в этом раунде CT")
        XCTAssertEqual(t.rows.map(\.name), ["bravo", "delta"])
    }

    func testATeamWithoutPlayersGivesAnEmptyPanel() {
        var oneSided = match
        oneSided.rounds[0].teams = [.t, .t, .t, .t, nil]
        let (ct, t) = panels(atTick: 1000, match: oneSided)
        XCTAssertTrue(ct.rows.isEmpty)
        XCTAssertEqual(t.rows.count, 4)
    }

    // ---- здоровье, оружие, инвентарь ---------------------------------------------------------------

    func testAliveRowAtTheStartOfTheRound() {
        let alpha = row(panels(atTick: 1000).t, "alpha")
        XCTAssertTrue(alpha.isAlive)
        XCTAssertEqual(alpha.hp, 100)
        XCTAssertEqual(alpha.activeWeapon, "AK-47")
        XCTAssertEqual(alpha.primary, "AK-47")
        XCTAssertEqual(alpha.pistol, "Glock-18")
        XCTAssertEqual(alpha.grenades, [])
        XCTAssertTrue(alpha.hasBomb)
        XCTAssertEqual(alpha.armor, 100)
        XCTAssertTrue(alpha.hasHelmet)
        XCTAssertFalse(alpha.hasDefuseKit)
        XCTAssertEqual(alpha.money, 800)
    }

    func testInventoryAndWeaponChangeAppliesFromTheirSnapshotOn() {
        // Снимок 2 (тик 1008): hp 60, оружие сменилось на Flashbang, в инвентаре 2 флешки и дым.
        let alpha = row(panels(atTick: 1008).t, "alpha")
        XCTAssertEqual(alpha.hp, 60)
        XCTAssertEqual(alpha.activeWeapon, "Flashbang")
        XCTAssertEqual(alpha.grenades, [GrenadeCount(kind: .flash, count: 2), GrenadeCount(kind: .smoke, count: 1)])
        XCTAssertTrue(alpha.hasBomb)

        // Тик 1007 ещё на снимке 1: смены снимка 2 не применяются.
        let earlier = row(panels(atTick: 1007).t, "alpha")
        XCTAssertEqual(earlier.hp, 100)
        XCTAssertEqual(earlier.activeWeapon, "AK-47")
        XCTAssertEqual(earlier.grenades, [])
    }

    func testDefuseKitHelmetAndAUnlistedActiveWeapon() {
        // delta: шлем+набор сапёра (флаги 3), броня 100, активное оружие до снимка 1 неизвестно.
        let atStart = row(panels(atTick: 1000).ct, "delta")
        XCTAssertTrue(atStart.hasHelmet && atStart.hasDefuseKit)
        XCTAssertEqual(atStart.armor, 100)
        XCTAssertNil(atStart.activeWeapon)
        XCTAssertEqual(atStart.primary, "M4A4")
        XCTAssertNil(atStart.pistol)
        XCTAssertFalse(atStart.hasBomb)
        XCTAssertEqual(atStart.money, 3000)

        let later = row(panels(atTick: 1004).ct, "delta")
        XCTAssertEqual(later.activeWeapon, "M4A4")
        XCTAssertEqual(later.hp, 90)
        XCTAssertEqual(later.money, 2900)
    }

    func testBravoHasAPistolAndNoPrimaryOrHelmet() {
        let bravo = row(panels(atTick: 1000).ct, "bravo")
        XCTAssertEqual(bravo.pistol, "USP-S")
        XCTAssertNil(bravo.primary)
        XCTAssertEqual(bravo.armor, 50)
        XCTAssertFalse(bravo.hasHelmet)
        XCTAssertNil(bravo.money, "у игрока нет данных о деньгах")
    }

    func testAPlayerWithoutInventoryDataHasAnEmptyRow() {
        let charlie = row(panels(atTick: 1000).t, "charlie")
        XCTAssertTrue(charlie.isAlive)
        XCTAssertEqual(charlie.hp, 100)
        XCTAssertNil(charlie.activeWeapon)
        XCTAssertNil(charlie.primary)
        XCTAssertEqual(charlie.grenades, [])
        XCTAssertEqual(charlie.armor, 0)
    }

    // ---- мёртвые -----------------------------------------------------------------------------------

    func testDeadByHpHasNoInventory() {
        // bravo на последнем снимке: hp 0 (в инвентаре была броня 50 и USP-S).
        let bravo = row(panels(atTick: 1012).ct, "bravo")
        XCTAssertFalse(bravo.isAlive)
        XCTAssertEqual(bravo.hp, 0)
        XCTAssertNil(bravo.activeWeapon)
        XCTAssertNil(bravo.pistol)
        XCTAssertEqual(bravo.armor, 0)
        XCTAssertEqual(bravo.grenades, [])
    }

    func testDeadByKillEventEvenThoughHpStillShowsFull() {
        // charlie: hp 100 на всех снимках, но убит на тике 1010.
        XCTAssertTrue(row(panels(atTick: 1009).t, "charlie").isAlive)
        let atKill = row(panels(atTick: 1010).t, "charlie")
        XCTAssertFalse(atKill.isAlive, "на тике убийства уже мёртв")
        XCTAssertEqual(atKill.hp, 0, "в строке мёртвого здоровье 0, а не устаревшие 100 из снимка")
        XCTAssertFalse(row(panels(atTick: 1012).t, "charlie").isAlive)
    }

    // ---- убийства и смерти в карточке --------------------------------------------------------------

    func testKillsAndDeathsGrowWithTheTickAndStayOnDeadCards() {
        // Фикстура: delta (CT) убил charlie (T) на тике 1010.
        XCTAssertEqual(row(panels(atTick: 1009).ct, "delta").kills, 0)
        XCTAssertEqual(row(panels(atTick: 1009).t, "charlie").deaths, 0)

        let delta = row(panels(atTick: 1010).ct, "delta")
        XCTAssertEqual(delta.kills, 1)
        XCTAssertEqual(delta.deaths, 0)

        let charlie = row(panels(atTick: 1012).t, "charlie")
        XCTAssertFalse(charlie.isAlive)
        XCTAssertEqual(charlie.deaths, 1, "у мёртвого карточка сохраняет счёт")
        XCTAssertEqual(charlie.kills, 0)
    }

    func testTheScoreIsForTheWholeMatchNotJustTheRound() {
        let two = ReplayFixtures.makeTwoRoundMatch()
        let result = TeamPanelBuilder.panels(match: two, round: two.rounds[1], tick: 1000)
        let alpha = result.flatMap(\.rows).first { $0.name == "alpha" }!
        // Раунд 1: alpha убил bravo (враг) и сам погиб от своего (charlie) -> 1 убийство, 1 смерть.
        XCTAssertEqual(alpha.kills, 1)
        XCTAssertEqual(alpha.deaths, 1)
    }

    // ---- границы тика и данных ---------------------------------------------------------------------

    func testTicksOutsideTheRoundAreClamped() {
        XCTAssertEqual(row(panels(atTick: 5).t, "alpha").hp, 100, "до начала — первый снимок")
        XCTAssertEqual(row(panels(atTick: 99_999).t, "alpha").hp, 60, "после конца — последний снимок")
    }

    func testAnItemIdOutsideTheDictionaryIsIgnoredNotACrash() {
        var broken = match
        broken.rounds[0].tracks[0].weapon = [WeaponChange(snapshotIndex: 0, weaponId: 99)]
        broken.rounds[0].tracks[0].inventory = [
            InventoryChange(snapshotIndex: 0, armor: 0, flags: 0, itemIds: [99, 3])
        ]
        let alpha = row(panels(atTick: 1000, match: broken).t, "alpha")
        XCTAssertNil(alpha.activeWeapon)
        XCTAssertEqual(alpha.primary, "AK-47", "известный предмет рядом с неизвестным остаётся")
    }

    func testARoundWithFewerTracksThanPlayersDoesNotCrash() {
        var short = match
        short.rounds[0].tracks = [short.rounds[0].tracks[0]] // данных остальных игроков нет
        let (ct, t) = panels(atTick: 1000, match: short)
        XCTAssertEqual(row(t, "alpha").hp, 100)
        XCTAssertFalse(row(ct, "bravo").isAlive, "нет данных — считается мёртвым")
    }

    func testGrenadeOrderIsStableRegardlessOfInventoryOrder() {
        var shuffled = match
        // Сначала HE и дым, потом флешка: в строке порядок всё равно флеш, дым, HE.
        shuffled.rounds[0].tracks[0].inventory = [
            InventoryChange(snapshotIndex: 0, armor: 0, flags: 0, itemIds: [6, 5, 4])
        ]
        let alpha = row(panels(atTick: 1000, match: shuffled).t, "alpha")
        XCTAssertEqual(
            alpha.grenades.map(\.kind), [.flash, .smoke, .he]
        )
    }

    // ---- реальные данные ---------------------------------------------------------------------------

    func testRealMatchRoundHasFiveByFive() throws {
        let gzipped = try MatchModelTestsHelpers.sampleMirageGzipped()
        let real = try MatchModel.decode(from: gzipped.gunzipped())
        let round = real.rounds[2]
        let tick = round.startTick + (round.endTick - round.startTick) / 2

        let result = TeamPanelBuilder.panels(match: real, round: round, tick: tick)

        XCTAssertEqual(result.map(\.team), [.ct, .t])
        for panel in result {
            XCTAssertEqual(panel.rows.map(\.slot), [1, 2, 3, 4, 5], "\(panel.team): пять игроков с номерами 1-5")
            for row in panel.rows {
                XCTAssertTrue((0...100).contains(row.hp))
                XCTAssertEqual(row.isAlive, row.hp > 0)
                XCTAssertFalse(row.name.isEmpty)
                if row.isAlive { XCTAssertNotNil(row.primary ?? row.pistol, "\(row.name): у живого есть оружие") }
            }
        }
        XCTAssertEqual(Set(result.flatMap(\.rows).map(\.playerIndex)).count, 10, "все десять игроков разные")
    }

    // ---- патроны ------------------------------------------------------------------------------------

    func testAmmoOfAGunInHandIsClipAndReserveAtThatSnapshot() {
        // alpha: AK-47 30/90 на снимке 0, 28/90 на снимке 1 (тик 1004).
        XCTAssertEqual(row(panels(atTick: 1000).t, "alpha").ammo, Ammo(clip: 30, reserve: 90))
        XCTAssertEqual(row(panels(atTick: 1005).t, "alpha").ammo, Ammo(clip: 28, reserve: 90))
        // bravo: пистолет тоже стрелковое оружие.
        XCTAssertEqual(row(panels(atTick: 1000).ct, "bravo").ammo, Ammo(clip: 12, reserve: 24))
    }

    func testAmmoIsHiddenForAGrenadeInHand() {
        // Со снимка 2 у alpha в руке флешка: игра отдаёт clip 0 / reserve 2 (число гранат), это не патроны.
        XCTAssertNil(row(panels(atTick: 1008).t, "alpha").ammo)
    }

    func testAmmoIsHiddenWhenUnknownOrWithoutAnActiveWeapon() {
        // delta до снимка 1 без активного оружия (clip 25 в данных не показываем).
        XCTAssertNil(row(panels(atTick: 1000).ct, "delta").ammo)
        // Снимок 2: обойма 10, но запас -1 (неизвестен) — не показываем половину; снимок 3: в обойме 5, запас 0 — это настоящее значение.
        XCTAssertNil(row(panels(atTick: 1008).ct, "delta").ammo)
        XCTAssertEqual(row(panels(atTick: 1012).ct, "delta").ammo, Ammo(clip: 5, reserve: 0))
    }

    func testAmmoIsHiddenForADeadPlayer() {
        // bravo на снимке 3 мёртв (hp 0, патроны -1), charlie убит по событию при hp 100 в данных.
        XCTAssertNil(row(panels(atTick: 1012).ct, "bravo").ammo)
        XCTAssertNil(row(panels(atTick: 1012).t, "charlie").ammo)
    }

    func testAmmoIsHiddenWhenTheMatchHasNoAmmoData() {
        var old = match
        for i in old.rounds[0].tracks.indices {
            old.rounds[0].tracks[i].clip = nil
            old.rounds[0].tracks[i].reserve = nil
        }
        let (ct, t) = panels(atTick: 1004, match: old)
        XCTAssertTrue((ct.rows + t.rows).allSatisfy { $0.ammo == nil })
        XCTAssertEqual(row(t, "alpha").activeWeapon, "AK-47", "остальное строки не страдает")
    }

    // ---- деньги ---------------------------------------------------------------------------------------

    func testZeroMoneyIsStillReported() {
        var broke = match
        broke.rounds[0].tracks[0].money = [0, 0, 0, 0]
        XCTAssertEqual(row(panels(atTick: 1004, match: broke).t, "alpha").money, 0, "0 — это число, а не «нет данных»")
        XCTAssertNil(row(panels(atTick: 1004).t, "charlie").money, "нет массива денег — нет значения")
    }
}
