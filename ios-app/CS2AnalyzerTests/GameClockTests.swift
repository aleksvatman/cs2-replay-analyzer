import XCTest
@testable import CS2Analyzer

/// In-game timer at a tick (stage N7b/UI). The round is built by hand, the expected seconds are counted
/// by hand from the formulas in `docs/format.md`, not by the same code.
///
/// Snapshots (index: tick, game time in ms): 0: 1000, 10 000; 1: 1004, 12 500; 2: 1008, 15 000;
/// 3: 1012, 17 500; 4: 1016, 20 000; 5: 1020, 22 500. The main time starts at 15 000 ms and
/// lasts 115 s. The bomb (where there is one) is planted at tick 1016 and explodes at 60 000 ms.
final class GameClockTests: XCTestCase {
    private func makeRound(planted: Bool = false, defused: Bool = false) -> Round {
        var round = ReplayFixtures.makeRound()
        round.startTick = 1000
        round.endTick = 1020
        round.ticks = [1000, 1004, 1008, 1012, 1016, 1020]
        round.gameTimes = [10_000, 12_500, 15_000, 17_500, 20_000, 22_500]
        round.roundStarts = Array(repeating: 15_000, count: 6)
        round.roundTime = 115
        if planted {
            round.bomb.plantTick = 1016
            round.bomb.blowTime = 60_000
        }
        if defused {
            round.bomb.endType = .defused
            round.bomb.endTick = 1020
        }
        return round
    }

    private func reading(_ round: Round, _ tick: Int) -> ClockReading? { GameClock.reading(round: round, tick: tick) }

    func testFreezeCountsDownToTheRoundStartRoundingUp() {
        let round = makeRound()
        // 15 000 - 10 000 = 5 s; 15 000 - 12 500 = 2.5 s -> 3 s.
        XCTAssertEqual(reading(round, 1000), ClockReading(phase: .freeze, seconds: 5))
        XCTAssertEqual(reading(round, 1004), ClockReading(phase: .freeze, seconds: 3))
    }

    func testLiveTimeStartsAtTheFullRoundTimeWhenTheFreezeEnds() {
        let round = makeRound()
        // The game time equals the start of the main time: 115 s, not a freeze time of 0 s.
        XCTAssertEqual(reading(round, 1008), ClockReading(phase: .live, seconds: 115))
        // 115 000 - 2 500 = 112 500 ms -> 113 s.
        XCTAssertEqual(reading(round, 1012), ClockReading(phase: .live, seconds: 113))
    }

    func testATickBetweenSnapshotsUsesTheSnapshotAtOrBeforeIt() {
        let round = makeRound()
        XCTAssertEqual(reading(round, 1011), reading(round, 1008))
        XCTAssertEqual(reading(round, 1999), reading(round, 1020), "after the end of the round: the last snapshot")
        XCTAssertEqual(reading(round, 5), reading(round, 1000), "before the start of the round: the first snapshot")
    }

    func testBombTimerReplacesTheRoundTimerFromThePlant() {
        let round = makeRound(planted: true)
        XCTAssertEqual(reading(round, 1012), ClockReading(phase: .live, seconds: 113), "the round timer before the plant")
        // 60 000 - 20 000 = 40 s; 60 000 - 22 500 = 37.5 s -> 38 s.
        XCTAssertEqual(reading(round, 1016), ClockReading(phase: .bomb, seconds: 40))
        XCTAssertEqual(reading(round, 1020), ClockReading(phase: .bomb, seconds: 38))
    }

    func testDefusedBombHidesTheTimerFromTheDefuseTick() {
        let round = makeRound(planted: true, defused: true)
        XCTAssertEqual(reading(round, 1018), ClockReading(phase: .bomb, seconds: 40))
        XCTAssertNil(reading(round, 1020))
    }

    func testPlantWithoutBlowTimeKeepsTheRoundTimer() {
        var round = makeRound(planted: true)
        round.bomb.blowTime = nil
        XCTAssertEqual(reading(round, 1016), ClockReading(phase: .live, seconds: 110), "115 000 - (20 000 - 15 000) = 110 000 ms")
    }

    func testTimeNeverGoesBelowZero() {
        var round = makeRound()
        round.gameTimes = [10_000, 12_500, 15_000, 140_000, 150_000, 160_000]
        XCTAssertEqual(reading(round, 1012), ClockReading(phase: .live, seconds: 0), "125 s of 115 have passed")
        var bomb = makeRound(planted: true)
        bomb.gameTimes = [10_000, 12_500, 15_000, 17_500, 61_000, 62_000]
        XCTAssertEqual(reading(bomb, 1016), ClockReading(phase: .bomb, seconds: 0))
    }

    func testNoDataMeansNoTimer() {
        var old = makeRound()
        old.gameTimes = nil
        old.roundStarts = nil
        old.roundTime = nil
        XCTAssertNil(reading(old, 1008), "the match was parsed before N7b")
        var noRoundTime = makeRound()
        noRoundTime.roundTime = nil
        XCTAssertEqual(reading(noRoundTime, 1000), ClockReading(phase: .freeze, seconds: 5), "the freeze time does not need the round length")
        XCTAssertNil(reading(noRoundTime, 1008), "the main time does")
        var short = makeRound()
        short.gameTimes = [10_000, 12_500]
        XCTAssertNil(reading(short, 1016), "the arrays are shorter than the snapshots")
    }

    func testTextIsMinutesAndTwoDigitSeconds() {
        XCTAssertEqual(ClockReading(phase: .live, seconds: 115).text, "1:55")
        XCTAssertEqual(ClockReading(phase: .live, seconds: 60).text, "1:00")
        XCTAssertEqual(ClockReading(phase: .bomb, seconds: 9).text, "0:09")
        XCTAssertEqual(ClockReading(phase: .bomb, seconds: 0).text, "0:00")
    }

    // ---- reading from JSON ------------------------------------------------------------------------

    func testNewFieldsRoundTripAndOldJsonStillDecodes() throws {
        var round = makeRound(planted: true)
        round.tracks[0].clip = [30, 28, 0, 0]
        round.tracks[0].reserve = [90, 90, 2, 2]
        let data = try JSONEncoder().encode(round)
        XCTAssertEqual(try JSONDecoder().decode(Round.self, from: data), round)

        // JSON of an old parsing: these keys are missing.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["gameTimes", "roundStarts", "roundTime"] { object[key] = nil }
        var bomb = try XCTUnwrap(object["bomb"] as? [String: Any])
        bomb["blowTime"] = nil
        object["bomb"] = bomb
        var tracks = try XCTUnwrap(object["tracks"] as? [[String: Any]])
        for i in tracks.indices { tracks[i]["clip"] = nil; tracks[i]["reserve"] = nil }
        object["tracks"] = tracks
        let old = try JSONDecoder().decode(Round.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.gameTimes)
        XCTAssertNil(old.roundStarts)
        XCTAssertNil(old.roundTime)
        XCTAssertNil(old.bomb.blowTime)
        XCTAssertTrue(old.tracks.allSatisfy { $0.clip == nil && $0.reserve == nil })
        XCTAssertEqual(old.ticks, round.ticks, "the rest is read as before")
    }
}
