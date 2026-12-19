import XCTest
@testable import CS2Analyzer

/// The data is `ReplayFixtures` (snapshots 1000, 1004, 1008, 1012; charlie is killed at tick 1010).
final class RoundSnapshotTests: XCTestCase {
    private let round = ReplayFixtures.makeRound()

    // ---- snapshot index ----------------------------------------------------------------------------

    func testIndexAtTick() {
        XCTAssertEqual(RoundSnapshot.index(atTick: 1000, in: round), 0)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1003, in: round), 0, "between the snapshots: the previous one")
        XCTAssertEqual(RoundSnapshot.index(atTick: 1004, in: round), 1)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1011, in: round), 2)
        XCTAssertEqual(RoundSnapshot.index(atTick: 1012, in: round), 3)
    }

    func testIndexIsClampedToTheRound() {
        XCTAssertEqual(RoundSnapshot.index(atTick: 900, in: round), 0, "before the start of the round")
        XCTAssertEqual(RoundSnapshot.index(atTick: 99_999, in: round), 3, "after the end of the round")
    }

    func testIndexOfARoundWithoutSnapshotsIsZero() {
        var empty = round
        empty.ticks = []
        XCTAssertEqual(RoundSnapshot.index(atTick: 1008, in: empty), 0)
    }

    // ---- is the player alive -----------------------------------------------------------------------

    func testHpAtTick() {
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1000, in: round), 100)
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1008, in: round), 60)
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 0, atTick: 1007, in: round), 100, "snapshot 1 is still in effect")
        XCTAssertNil(RoundSnapshot.hp(playerIndex: 42, atTick: 1000, in: round), "no such player")
        XCTAssertNil(RoundSnapshot.hp(playerIndex: -1, atTick: 1000, in: round), "the world")
    }

    func testHasDiedIsInclusiveOfTheKillTick() {
        XCTAssertFalse(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1009, in: round))
        XCTAssertTrue(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1010, in: round))
        XCTAssertTrue(RoundSnapshot.hasDied(playerIndex: 2, byTick: 1012, in: round))
        XCTAssertFalse(RoundSnapshot.hasDied(playerIndex: 0, byTick: 1012, in: round), "the killer does not die")
    }

    func testAliveNeedsPositiveHpAndNoDeathEvent() {
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 0, atTick: 1008, in: round))
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 1, atTick: 1012, in: round), "hp == 0 in the last snapshot")
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 1, atTick: 1008, in: round))
        // The hp in the snapshot is still 100, but the kill has happened: the last kill of a round is not visible in hp.
        XCTAssertEqual(RoundSnapshot.hp(playerIndex: 2, atTick: 1012, in: round), 100)
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 2, atTick: 1012, in: round))
        XCTAssertTrue(RoundSnapshot.isAlive(playerIndex: 2, atTick: 1008, in: round))
    }

    func testPlayerWithoutDataIsDead() {
        XCTAssertFalse(RoundSnapshot.isAlive(playerIndex: 42, atTick: 1000, in: round))
    }

    // ---- weapon and inventory ----------------------------------------------------------------------

    func testActiveWeaponIsTheLastChangeNotAfterTheSnapshot() {
        let alpha = round.tracks[0] // weapon 3 from snapshot 0, weapon 4 from snapshot 2
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 0), 3)
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 1), 3)
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 2), 4, "a change exactly in this snapshot is already in effect")
        XCTAssertEqual(RoundSnapshot.activeWeaponId(alpha, atSnapshot: 3), 4)
    }

    func testActiveWeaponBeforeTheFirstChangeIsNil() {
        let delta = round.tracks[3] // the first change is in snapshot 1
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
