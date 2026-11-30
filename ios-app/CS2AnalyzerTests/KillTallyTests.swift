import XCTest
@testable import CS2Analyzer

/// Убийства и смерти за матч к тику (`KillTally`). Данные — `ReplayFixtures` (два раунда с разными
/// сторонами, ожидания посчитаны от руки; описание событий в `makeEarlierRound`).
final class KillTallyTests: XCTestCase {
    private func tally(_ match: MatchModel, roundNumber: Int, tick: Int) -> [Int: KillDeathCount] {
        let round = match.rounds.first { $0.number == roundNumber }!
        return KillTally.tally(match: match, round: round, tick: tick)
    }

    // ---- один раунд --------------------------------------------------------------------------------

    func testNothingCountsBeforeTheFirstKillAndTheKillTickIsInclusive() {
        let match = ReplayFixtures.makeMatch() // единственный раунд: delta (CT) убил charlie (T) на тике 1010
        XCTAssertTrue(tally(match, roundNumber: 1, tick: 1009).isEmpty)

        let atKill = tally(match, roundNumber: 1, tick: 1010)
        XCTAssertEqual(atKill[3], KillDeathCount(kills: 1, deaths: 0))
        XCTAssertEqual(atKill[2], KillDeathCount(kills: 0, deaths: 1))
        XCTAssertNil(atKill[0], "не участвовавшие в событиях не появляются")
    }

    // ---- несколько раундов -------------------------------------------------------------------------

    func testEarlierRoundsCountInFullAndTheCurrentOneUpToTheTick() {
        let match = ReplayFixtures.makeTwoRoundMatch()

        // Раунд 2, до его убийства (тик 1009): только раунд 1.
        let before = tally(match, roundNumber: 2, tick: 1009)
        // Раунд 1: alpha убил bravo (враг, alpha CT / bravo T) -> kill alpha, death bravo;
        // charlie убил alpha — оба CT, это убийство своего: death alpha, kill charlie НЕ считается;
        // delta погиб от мира (killer -1): death delta.
        XCTAssertEqual(before[0], KillDeathCount(kills: 1, deaths: 1))
        XCTAssertEqual(before[1], KillDeathCount(kills: 0, deaths: 1))
        XCTAssertNil(before[2], "убийство своего не даёт убийства")
        XCTAssertEqual(before[3], KillDeathCount(kills: 0, deaths: 1))

        // Раунд 2, тик 1010: delta (CT) убил charlie (T) — враг.
        let after = tally(match, roundNumber: 2, tick: 1010)
        XCTAssertEqual(after[3], KillDeathCount(kills: 1, deaths: 1), "убийство врага + смерть от мира в раунде 1")
        XCTAssertEqual(after[2], KillDeathCount(kills: 0, deaths: 1), "смерть засчитывается")
        XCTAssertEqual(after[0], KillDeathCount(kills: 1, deaths: 1), "остальные без изменений")
    }

    func testTeamsOfEachRoundDecideWhatIsATeamKill() {
        // В раунде 1 alpha убил bravo как врага (alpha CT, bravo T) — это убийство (см. тест выше). Если
        // в том раунде они союзники, это убийство своего: убийств нет, смерть bravo остаётся.
        var match = ReplayFixtures.makeTwoRoundMatch()
        match.rounds[0].teams = [.ct, .ct, .ct, .t, nil]
        let counted = tally(match, roundNumber: 2, tick: 1000)
        XCTAssertEqual(counted[0], KillDeathCount(kills: 0, deaths: 1), "alpha: убийство союзника не в счёт, сам погиб")
        XCTAssertEqual(counted[1]?.deaths, 1, "смерть считается всегда")
    }

    func testLaterRoundsAreIgnored() {
        var match = ReplayFixtures.makeTwoRoundMatch()
        var later = ReplayFixtures.makeRound()
        later.number = 3
        // bravo (CT) убивает charlie (T) в раунде 3.
        later.events.kills = [Kill(tick: 5000, killer: 1, victim: 2, assister: -1, weapon: 3, flags: 0)]
        match.rounds.append(later)

        let result = tally(match, roundNumber: 2, tick: 9999)

        XCTAssertEqual(result[1]?.kills ?? 0, 0, "убийство третьего раунда не входит в счёт второго")
        XCTAssertEqual(result[2]?.deaths, 1, "charlie: только смерть второго раунда, не третьего")
    }

    func testSuicideCountsAsADeathOnly() {
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 0, assister: -1, weapon: 3, flags: 0)]
        let result = tally(match, roundNumber: 1, tick: 1012)
        XCTAssertEqual(result[0], KillDeathCount(kills: 0, deaths: 1))
    }

    func testASuicideOfAPlayerWithoutASideIsStillNotAKill() {
        // Сторона неизвестна: проверка «свой» ничего не скажет, самоубийство исключает только killer == victim.
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].teams = [nil, .ct, .t, .ct, nil]
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 0, assister: -1, weapon: 3, flags: 0)]
        XCTAssertEqual(tally(match, roundNumber: 1, tick: 1012)[0], KillDeathCount(kills: 0, deaths: 1))
    }

    func testAKillWithAnUnknownSideCountsAsAKill() {
        // У убийцы стороны в раунде нет данных: «свой» определить нельзя, значит это убийство (как в stats.rs).
        var match = ReplayFixtures.makeMatch()
        match.rounds[0].teams = [nil, .ct, .t, .ct, nil]
        match.rounds[0].events.kills = [Kill(tick: 1004, killer: 0, victim: 2, assister: -1, weapon: 3, flags: 0)]
        XCTAssertEqual(tally(match, roundNumber: 1, tick: 1012)[0]?.kills, 1)
    }

    // ---- реальные данные: итог совпадает со статистикой парсера ------------------------------------

    func testTotalsAtTheEndOfTheMatchEqualTheParserStatistics() throws {
        for resource in ["sample_mirage", "sample_ancient"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: resource, withExtension: "json.gz"))
            let match = try MatchModel.decode(from: try Data(contentsOf: url).gunzipped())
            let last = try XCTUnwrap(match.rounds.last)

            let result = KillTally.tally(match: match, round: last, tick: last.endTick)

            XCTAssertFalse(match.stats.perPlayer.isEmpty)
            for stat in match.stats.perPlayer {
                let mine = result[stat.player] ?? KillDeathCount()
                XCTAssertEqual(mine.kills, stat.kills, "\(resource): убийства игрока \(stat.player)")
                XCTAssertEqual(mine.deaths, stat.deaths, "\(resource): смерти игрока \(stat.player)")
            }
        }
    }
}
