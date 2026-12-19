import XCTest
@testable import CS2Analyzer

/// Team panels at a given tick (stage N7). The data is `ReplayFixtures`, the expected values are counted
/// from it by hand (see the comments in every test).
final class TeamPanelBuilderTests: XCTestCase {
    private let match = ReplayFixtures.makeMatch()

    private func panels(atTick tick: Int, match: MatchModel? = nil) -> (ct: TeamPanel, t: TeamPanel) {
        let match = match ?? self.match
        let result = TeamPanelBuilder.panels(match: match, round: match.rounds[0], tick: tick)
        XCTAssertEqual(result.map(\.team), [.ct, .t], "order of the panels: CT, then T")
        return (result[0], result[1])
    }

    private func row(_ panel: TeamPanel, _ name: String, file: StaticString = #filePath, line: UInt = #line) -> TeamPanelRow {
        guard let row = panel.rows.first(where: { $0.name == name }) else {
            XCTFail("no row \"\(name)\"", file: file, line: line)
            return panel.rows[0]
        }
        return row
    }

    // ---- players and numbers -----------------------------------------------------------------------

    func testSlotsAreNumberedWithinEachTeamByPlayerIndex() {
        let slots = TeamPanelBuilder.slots(match: match, round: match.rounds[0])
        // T: alpha(0) -> 1, charlie(2) -> 2; CT: bravo(1) -> 1, delta(3) -> 2; echo has no side.
        XCTAssertEqual(slots, [0: 1, 2: 2, 1: 1, 3: 2])
    }

    func testPanelsHoldTheRightPlayersInIndexOrder() {
        let (ct, t) = panels(atTick: 1000)
        XCTAssertEqual(ct.rows.map(\.name), ["bravo", "delta"])
        XCTAssertEqual(ct.rows.map(\.slot), [1, 2])
        XCTAssertEqual(t.rows.map(\.name), ["alpha", "charlie"])
        XCTAssertEqual(t.rows.map(\.slot), [1, 2])
        XCTAssertFalse((ct.rows + t.rows).contains { $0.name == "echo" }, "a player without a side is not in the panels")
    }

    func testSidesAreTakenFromTheRoundNotFromTheFinalTeam() {
        var swapped = match
        swapped.rounds[0].teams = [.ct, .t, .ct, .t, nil] // the sides are swapped (half-time)
        let (ct, t) = panels(atTick: 1000, match: swapped)
        XCTAssertEqual(ct.rows.map(\.name), ["alpha", "charlie"], "in `finalTeam` they are T, but in this round they are CT")
        XCTAssertEqual(t.rows.map(\.name), ["bravo", "delta"])
    }

    func testATeamWithoutPlayersGivesAnEmptyPanel() {
        var oneSided = match
        oneSided.rounds[0].teams = [.t, .t, .t, .t, nil]
        let (ct, t) = panels(atTick: 1000, match: oneSided)
        XCTAssertTrue(ct.rows.isEmpty)
        XCTAssertEqual(t.rows.count, 4)
    }

    // ---- health, weapon, inventory -----------------------------------------------------------------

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
        // Snapshot 2 (tick 1008): hp 60, the weapon changed to a Flashbang, 2 flashbangs and a smoke in the inventory.
        let alpha = row(panels(atTick: 1008).t, "alpha")
        XCTAssertEqual(alpha.hp, 60)
        XCTAssertEqual(alpha.activeWeapon, "Flashbang")
        XCTAssertEqual(alpha.grenades, [GrenadeCount(kind: .flash, count: 2), GrenadeCount(kind: .smoke, count: 1)])
        XCTAssertTrue(alpha.hasBomb)

        // Tick 1007 is still snapshot 1: the changes of snapshot 2 do not apply.
        let earlier = row(panels(atTick: 1007).t, "alpha")
        XCTAssertEqual(earlier.hp, 100)
        XCTAssertEqual(earlier.activeWeapon, "AK-47")
        XCTAssertEqual(earlier.grenades, [])
    }

    func testDefuseKitHelmetAndAUnlistedActiveWeapon() {
        // delta: helmet + defuse kit (flags 3), armour 100, the active weapon before snapshot 1 is unknown.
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
        XCTAssertNil(bravo.money, "the player has no money data")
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

    // ---- dead players ------------------------------------------------------------------------------

    func testDeadByHpHasNoInventory() {
        // bravo in the last snapshot: hp 0 (the inventory had armour 50 and a USP-S).
        let bravo = row(panels(atTick: 1012).ct, "bravo")
        XCTAssertFalse(bravo.isAlive)
        XCTAssertEqual(bravo.hp, 0)
        XCTAssertNil(bravo.activeWeapon)
        XCTAssertNil(bravo.pistol)
        XCTAssertEqual(bravo.armor, 0)
        XCTAssertEqual(bravo.grenades, [])
    }

    func testDeadByKillEventEvenThoughHpStillShowsFull() {
        // charlie: hp 100 in all the snapshots, but killed at tick 1010.
        XCTAssertTrue(row(panels(atTick: 1009).t, "charlie").isAlive)
        let atKill = row(panels(atTick: 1010).t, "charlie")
        XCTAssertFalse(atKill.isAlive, "already dead at the kill tick")
        XCTAssertEqual(atKill.hp, 0, "the row of a dead player shows health 0, not the outdated 100 from the snapshot")
        XCTAssertFalse(row(panels(atTick: 1012).t, "charlie").isAlive)
    }

    // ---- kills and deaths in the card --------------------------------------------------------------

    func testKillsAndDeathsGrowWithTheTickAndStayOnDeadCards() {
        // Fixture: delta (CT) killed charlie (T) at tick 1010.
        XCTAssertEqual(row(panels(atTick: 1009).ct, "delta").kills, 0)
        XCTAssertEqual(row(panels(atTick: 1009).t, "charlie").deaths, 0)

        let delta = row(panels(atTick: 1010).ct, "delta")
        XCTAssertEqual(delta.kills, 1)
        XCTAssertEqual(delta.deaths, 0)

        let charlie = row(panels(atTick: 1012).t, "charlie")
        XCTAssertFalse(charlie.isAlive)
        XCTAssertEqual(charlie.deaths, 1, "the card of a dead player keeps the score")
        XCTAssertEqual(charlie.kills, 0)
    }

    func testTheScoreIsForTheWholeMatchNotJustTheRound() {
        let two = ReplayFixtures.makeTwoRoundMatch()
        let result = TeamPanelBuilder.panels(match: two, round: two.rounds[1], tick: 1000)
        let alpha = result.flatMap(\.rows).first { $0.name == "alpha" }!
        // Round 1: alpha killed bravo (an enemy) and was killed by a teammate (charlie) -> 1 kill, 1 death.
        XCTAssertEqual(alpha.kills, 1)
        XCTAssertEqual(alpha.deaths, 1)
    }

    // ---- limits of the tick and the data -----------------------------------------------------------

    func testTicksOutsideTheRoundAreClamped() {
        XCTAssertEqual(row(panels(atTick: 5).t, "alpha").hp, 100, "before the start: the first snapshot")
        XCTAssertEqual(row(panels(atTick: 99_999).t, "alpha").hp, 60, "after the end: the last snapshot")
    }

    func testAnItemIdOutsideTheDictionaryIsIgnoredNotACrash() {
        var broken = match
        broken.rounds[0].tracks[0].weapon = [WeaponChange(snapshotIndex: 0, weaponId: 99)]
        broken.rounds[0].tracks[0].inventory = [
            InventoryChange(snapshotIndex: 0, armor: 0, flags: 0, itemIds: [99, 3])
        ]
        let alpha = row(panels(atTick: 1000, match: broken).t, "alpha")
        XCTAssertNil(alpha.activeWeapon)
        XCTAssertEqual(alpha.primary, "AK-47", "a known item next to an unknown one stays")
    }

    func testARoundWithFewerTracksThanPlayersDoesNotCrash() {
        var short = match
        short.rounds[0].tracks = [short.rounds[0].tracks[0]] // no data for the other players
        let (ct, t) = panels(atTick: 1000, match: short)
        XCTAssertEqual(row(t, "alpha").hp, 100)
        XCTAssertFalse(row(ct, "bravo").isAlive, "no data counts as dead")
    }

    func testGrenadeOrderIsStableRegardlessOfInventoryOrder() {
        var shuffled = match
        // HE and smoke first, then a flashbang: the order in the row is still flash, smoke, HE.
        shuffled.rounds[0].tracks[0].inventory = [
            InventoryChange(snapshotIndex: 0, armor: 0, flags: 0, itemIds: [6, 5, 4])
        ]
        let alpha = row(panels(atTick: 1000, match: shuffled).t, "alpha")
        XCTAssertEqual(
            alpha.grenades.map(\.kind), [.flash, .smoke, .he]
        )
    }

    // ---- real data ---------------------------------------------------------------------------------

    func testRealMatchRoundHasFiveByFive() throws {
        let gzipped = try MatchModelTestsHelpers.sampleMirageGzipped()
        let real = try MatchModel.decode(from: gzipped.gunzipped())
        let round = real.rounds[2]
        let tick = round.startTick + (round.endTick - round.startTick) / 2

        let result = TeamPanelBuilder.panels(match: real, round: round, tick: tick)

        XCTAssertEqual(result.map(\.team), [.ct, .t])
        for panel in result {
            XCTAssertEqual(panel.rows.map(\.slot), [1, 2, 3, 4, 5], "\(panel.team): five players with numbers 1-5")
            for row in panel.rows {
                XCTAssertTrue((0...100).contains(row.hp))
                XCTAssertEqual(row.isAlive, row.hp > 0)
                XCTAssertFalse(row.name.isEmpty)
                if row.isAlive { XCTAssertNotNil(row.primary ?? row.pistol, "\(row.name): a living player has a weapon") }
            }
        }
        XCTAssertEqual(Set(result.flatMap(\.rows).map(\.playerIndex)).count, 10, "all the ten players are different")
    }

    // ---- ammo ---------------------------------------------------------------------------------------

    func testAmmoOfAGunInHandIsClipAndReserveAtThatSnapshot() {
        // alpha: AK-47 30/90 in snapshot 0, 28/90 in snapshot 1 (tick 1004).
        XCTAssertEqual(row(panels(atTick: 1000).t, "alpha").ammo, Ammo(clip: 30, reserve: 90))
        XCTAssertEqual(row(panels(atTick: 1005).t, "alpha").ammo, Ammo(clip: 28, reserve: 90))
        // bravo: a pistol is a firearm too.
        XCTAssertEqual(row(panels(atTick: 1000).ct, "bravo").ammo, Ammo(clip: 12, reserve: 24))
    }

    func testAmmoIsHiddenForAGrenadeInHand() {
        // From snapshot 2 alpha holds a flashbang: the game gives clip 0 / reserve 2 (the number of grenades), which is not ammo.
        XCTAssertNil(row(panels(atTick: 1008).t, "alpha").ammo)
    }

    func testAmmoIsHiddenWhenUnknownOrWithoutAnActiveWeapon() {
        // delta has no active weapon before snapshot 1 (the clip 25 in the data is not shown).
        XCTAssertNil(row(panels(atTick: 1000).ct, "delta").ammo)
        // Snapshot 2: magazine 10, but the reserve is -1 (unknown), so half of it is not shown; snapshot 3: 5 in the magazine, reserve 0 is a real value.
        XCTAssertNil(row(panels(atTick: 1008).ct, "delta").ammo)
        XCTAssertEqual(row(panels(atTick: 1012).ct, "delta").ammo, Ammo(clip: 5, reserve: 0))
    }

    func testAmmoIsHiddenForADeadPlayer() {
        // bravo is dead in snapshot 3 (hp 0, ammo -1), charlie is killed by the event with hp 100 in the data.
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
        XCTAssertEqual(row(t, "alpha").activeWeapon, "AK-47", "the rest of the row is not affected")
    }

    // ---- money ----------------------------------------------------------------------------------------

    func testZeroMoneyIsStillReported() {
        var broke = match
        broke.rounds[0].tracks[0].money = [0, 0, 0, 0]
        XCTAssertEqual(row(panels(atTick: 1004, match: broke).t, "alpha").money, 0, "0 is a number, not \"no data\"")
        XCTAssertNil(row(panels(atTick: 1004).t, "charlie").money, "no money array means no value")
    }
}
