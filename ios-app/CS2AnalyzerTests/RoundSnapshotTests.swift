import XCTest
@testable import CS2Analyzer

/// Данные — `ReplayFixtures` (снимки 1000, 1004, 1008, 1012; charlie убит на тике 1010).
final class RoundSnapshotTests: XCTestCase {
    private let round = ReplayFixtures.makeRound()

    // ---- индекс снимка -----------------------------------------------------------------------------

    func testIndexAtTick() {
        XCTAssertEqual(RoundSnapshot.index(atTick: 1000, in: round), 0)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1003, in: round), 0, "между снимками — предыдущий")
        XCTAssertEqual(RoundSnapshot.index(atTick: 1004, in: round), 1)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1011, in: round), 2)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1012, in: round), 3)
    }

    func testIndexIsClampedToTheRound() {
        XCTAssertEqual(RoundSnapshot.index(atTick: 900, in: round), 0, "до начала раунда")
        XCTAssertEqual(RoundSnapshot.index(atTick: 99_999, in: round), 3, "после конца раунда")
    }

    func testIndexOfARoundWithoutSnapshotsIsZero() {
        var empty = round
        empty.ticks = []
        XCTAssertEqual(RoundSnapshot.index(atTick: 1008, in: empty), 0)
    }

    // ---- жив ли игрок ------------------------------------------------------------------------------

    func testHpAtTick() {
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1000, in: round), 100)
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1008, in: round), 60)
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1007, in: round), 100, "снимок 1 ещё действует")
        XCTAssertNil(RoundSnapshot.hp(playerIndex: 42, atTick: 1000, in: round), "нет такого игрока")
        XCTAssertNil(RoundSnapshot.hp(playerIndex: -1, atTick: 1000, in: round), "мир")
    }

    func testHasDiedIsInclusiveOfTheKillTick() {
        XCTAssertFalse(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1009, in: round))
        XCTAssertTrue(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1010, in: round))
        XCTAssertTrue(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1012, in: round))
        XCTAssertFalse(RoundSnapshot.hasDied(playerIndex: 0, byTick: 1012, in: round), "убийца не умирает")
    }

    func testAliveNeedsPositiveHpAndNoDeathEvent() {
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 0, atTick: 1008, in: round))
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 1, atTick: 1012, in: round), "hp == 0 на последнем снимке")
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 1, atTick: 1008, in: round))
        // hp в снимке ещё 100, но убийство уже было: последнее убийство раунда в hp не видно.
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 2, atTick: 1012, in: round), 100)
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 2, atTick: 1012, in: round))
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 2, atTick: 1008, in: round))
    }

    func testPlayerWithoutDataIsDead() {
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 42, atTick: 1000, in: round))
    }

    // ---- оружие и инвентарь ------------------------------------------------------------------------

    func testActiveWeaponIsTheLastChangeNotAfterTheSnapshot() {
        let alpha = round.tracks[0] // оружие 3 с снимка 0, оружие 4 с снимка 2
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 0), 3)
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 1), 3)
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 2), 4, "смена ровно на этом снимке уже действует")
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 3), 4)
    }

    func testActiveWeaponBeforeTheFirstChangeIsNil() {
        let delta = round.tracks[3] // первая смена на снимке 1
        XCTAssertNil(RoundSnapshot.activeWeaponId(delta, atSnapshot: 0))
        XCTAssertEqual(RoundSnapshot.activeWeaponId(delta, atSnapshot: 1), 8)
        XCTAssertNil(RoundSnapshot.activeWeaponId(PlayerTrack(), atSnapshot: 0))
    }

    func testInventoryIsTheLastRecordNotAfterTheSnapshot() {
        let alpha = round.tracks[0]
        XCTAssertEqual(RoundSnapshot.inventory(alpha, atSnapshot: 1)?.itemIds, [0, 1, 2, 3])
        XCTAssertEqual(RoundSnapshot.inventory(alpha, atSnapshot: 2)?.itemIds, [0, 1, 2, 3, 4, 4, 5])
        XCTAssertNil(RoundSnapshot.inventory(PlayerTrack(), atSnapshot: 3))
    }
}
