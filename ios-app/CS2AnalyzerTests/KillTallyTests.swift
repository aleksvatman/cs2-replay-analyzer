import XCTest
@testable import CS2Analyzer

/// Kills and deaths of the match by a tick (`KillTally`). The data is `ReplayFixtures` (two rounds with different
/// sides, the expected values are counted by hand; the events are described in `makeEarlierRound`).
final class KillTallyTests: XCTestCase {
    private func tally(_ match: MatchModel, roundNumber: Int, tick: Int) -> [Int: KillDeathCount] {
        let round = match.rounds.first { $0.number == roundNumber }!
        return KillTally.tally(match: match, round: round, tick: tick)
    }

    // ---- one round ---------------------------------------------------------------------------------

    func testNothingCountsBeforeTheFirstKillAndTheKillTickIsInclusive() {
        let match = ReplayFixtures.makeMatch() // the only round: delta (CT) killed charlie (T) at tick 1010
        XCTAssertTrue(tally(match, roundNumber: 1, tick: 1009).isEmpty)

        let atKill = tally(match, roundNumber: 1, tick: 1010)
        XCTAssertEqual(atKill[3], KillDeathCount(kills: 1, deaths: 0))
        XCTAssertEqual(atKill[2], KillDeathCount(kills: 0, deaths: 1))
        XCTAssertNil(atKill[0], "those who took no part in the events do not appear")
    }

    // ---- several rounds ----------------------------------------------------------------------------

    func testEarlierRoundsCountInFullAndTheCurrentOneUpToTheTick() {
        let match = ReplayFixtures.makeTwoRoundMatch()

        // Round 2, before its kill (tick 1009): only round 1.
        let before = tally(match, roundNumber: 2, tick: 1009)
        // Round 1: alpha killed bravo (an enemy, alpha CT / bravo T) -> kill for alpha, death for bravo;
        // charlie killed alpha, both are CT, a team kill: death for alpha, the kill of charlie does NOT count;
        // delta died from the world (killer -1): death for delta.
        XCTAssertEqual(before[0], KillDeathCount(kills: 1, deaths: 1))
        XCTAssertEqual(before[1], KillDeathCount(kills: 0, deaths: 1))
        XCTAssertNil(before[2], "a team kill gives no kill")
        XCTAssertEqual(before[3], KillDeathCount(kills: 0, deaths: 1))

        // Round 2, tick 1010: delta (CT) killed charlie (T), an enemy.
        let after = tally(match, roundNumber: 2, tick: 1010)
        XCTAssertEqual(after[3], KillDeathCount(kills: 1, deaths: 1), "killed an enemy + died from the world in round 1")
        XCTAssertEqual(after[2], KillDeathCount(kills: 0, deaths: 1), "the death counts")
        XCTAssertEqual(after[0], KillDeathCount(kills: 1, deaths: 1), "the others are unchanged")
    }

    func testTeamsOfEachRoundDecideWhatIsATeamKill() {
        // In round 1 alpha killed bravo as an enemy (alpha CT, bravo T), which is a kill (see the test above). If
        // they are teammates in that round, it is a team kill: no kills, the death of bravo stays.
        var match = ReplayFixtures.makeTwoRoundMatch()
        match.rounds[0].teams = [.ct, .ct, .ct, .t, nil]
        let counted = tally(match, roundNumber: 2, tick: 1000)
        XCTAssertEqual(counted[0], KillDeathCount(kills: 0, deaths: 1), "alpha: the team kill does not count, died himself")
        XCTAssertEqual(counted[1]?.deaths, 1, "a death always counts")
    }

    func testLaterRoundsAreIgnored() {
        var match = ReplayFixtures.makeTwoRoundMatch()
        var later = ReplayFixtures.makeRound()
        later.number = 3
        // bravo (CT) kills charlie (T) in round 3.
        later.events.kills = [Kill(tick: 5000, killer: 1, victim: 2, assister: -1, weapon: 3, flags: 0)]
        match.rounds.append(later)

        let result = tally(match, roundNumber: 2, tick: 9999)

        XCTAssertEqual(result[1]?.kills ?? 0, 0, "a kill of the third round is not in the count of the second")
        XCTAssertEqual(result[2]?.deaths, 1, "charlie: only the death of the second round, not of the third")
    }

    func testSuicideCountsAsADeathOnly() {
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 0, assister: -1, weapon: 3, flags: 0)]
        let result = tally(match, roundNumber: 1, tick: 1012)
        XCTAssertEqual(result[0], KillDeathCount(kills: 0, deaths: 1))
    }

    func testASuicideOfAPlayerWithoutASideIsStillNotAKill() {
        // The side is unknown: the teammate check says nothing, only killer == victim excludes a suicide.
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].teams = [nil, .ct, .t, .ct, nil]
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 0, assister: -1, weapon: 3, flags: 0)]
        XCTAssertEqual(tally(match, roundNumber: 1, tick: 1012)[0], KillDeathCount(kills: 0, deaths: 1))
    }

    func testAKillWithAnUnknownSideCountsAsAKill() {
        // The killer has no side in the round: a teammate cannot be told, so it is a kill (as in stats.rs).
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].teams = [nil, .ct, .t, .ct, nil]
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 2, assister: -1, weapon: 3, flags: 0)]
        XCTAssertEqual(tally(match, roundNumber: 1, tick: 1012)[0]?.kills, 1)
    }

    // ---- real data: the total equals the parser's statistics ---------------------------------------

    func testTotalsAtTheEndOfTheMatchEqualTheParserStatistics() throws {
        for resource in ["sample_mirage", "sample_ancient"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: resource, withExtension: "json.gz"))
            let match = try MatchModel.decode(from: try Data(contentsOf: url).gunzipped())
            let last = try XCTUnwrap(match.rounds.last)

            let result = KillTally.tally(match: match, round: last, tick: last.endTick)

            XCTAssertFalse(match.stats.perPlayer.isEmpty)
            for stat in match.stats.perPlayer {
                let mine = result[stat.player] ?? KillDeathCount()
                XCTAssertEqual(mine.kills, stat.kills, "\(resource): kills of player \(stat.player)")
                XCTAssertEqual(mine.deaths, stat.deaths, "\(resource): deaths of player \(stat.player)")
            }
        }
    }
}
