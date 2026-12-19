import XCTest
@testable import CS2Analyzer

/// Team tables of the map and round screens. Synthetic rounds: players 0, 1, 2 are T, players 3, 4, 5 are CT
/// (unless a test says otherwise), 64 ticks per second, the round ends at tick 5000. All the expected values
/// are counted by hand.
final class ScoreboardTests: XCTestCase {
    private let sides: [Team?] = [.t, .t, .t, .ct, .ct, .ct]

    private func kill(_ tick: Int, _ killer: Int, _ victim: Int) -> Kill {
        Kill(tick: tick, killer: killer, victim: victim, assister: -1, weapon: 0, flags: 0)
    }

    private func makeRound(
        _ kills: [Kill], winner: Team? = .t, sides: [Team?]? = nil, summary: [PlayerRound]? = nil, number: Int = 1
    ) -> Round {
        let sides = sides ?? self.sides
        return Round(
            number: number, startTick: 0, freezeEndTick: nil, endTick: 5000, winner: winner, ticks: [0], teams: sides,
            tracks: Array(repeating: PlayerTrack(), count: sides.count), events: RoundEvents(kills: kills), bomb: Bomb(),
            grenades: [], summary: summary ?? Array(repeating: PlayerRound(), count: sides.count), reason: 1
        )
    }

    private func makeMatch(_ rounds: [Round], stats: [PlayerStats] = []) -> MatchModel {
        MatchModel(
            schemaVersion: supportedSchemaVersion, map: "de_test", tickRate: 64,
            players: (0..<(rounds.first?.teams.count ?? 0)).map {
                Player(index: $0, steamId: UInt64($0), name: "p\($0)", finalTeam: nil)
            },
            weapons: [], rounds: rounds, stats: Stats(perPlayer: stats)
        )
    }

    private func stats(_ player: Int, kills: Int = 0, damage: Int = 0) -> PlayerStats {
        PlayerStats(
            player: player, rounds: 1, kills: kills, deaths: 4, assists: 3, teamKills: 0, damage: damage, headshots: 2,
            hsPercent: 0, adr: 81.25, kastPercent: 57.9, flashAssists: 1, enemiesBlinded: 0, enemyBlindMs: 0
        )
    }

    private func highlights(_ kills: [Kill], winner: Team? = .t, sides: [Team?]? = nil) -> RoundHighlights {
        RoundHighlights(round: makeRound(kills, winner: winner, sides: sides), tickRate: 64)
    }

    // MARK: - Opening duel

    func testOpeningDuelIsTheFirstKillOfAnEnemy() {
        // World death, team kill and suicide come first and do not count.
        let result = highlights([kill(10, -1, 0), kill(20, 3, 4), kill(30, 5, 5), kill(40, 1, 3), kill(50, 2, 5)])
        XCTAssertEqual(result.openingKiller, 1)
        XCTAssertEqual(result.openingVictim, 3)
    }

    func testRoundWithoutKillsHasNoHighlights() {
        let result = highlights([])
        XCTAssertNil(result.openingKiller)
        XCTAssertNil(result.openingVictim)
        XCTAssertNil(result.clutchPlayer)
        XCTAssertTrue(result.tradedDeaths.isEmpty)
    }

    func testKillAfterTheEndOfTheRoundIsNotAnOpeningDuel() {
        XCTAssertNil(highlights([kill(5001, 0, 3)]).openingKiller)
        XCTAssertEqual(highlights([kill(5000, 0, 3)]).openingKiller, 0, "the kill that ends the round counts")
    }

    // MARK: - Traded deaths

    func testDeathIsTradedWithinFiveSecondsInclusive() {
        // 5 seconds are 320 ticks.
        XCTAssertEqual(highlights([kill(100, 0, 3), kill(420, 4, 0)]).tradedDeaths, [3: 1])
        XCTAssertEqual(highlights([kill(100, 0, 3), kill(421, 4, 0)]).tradedDeaths, [:])
    }

    func testOnlyATeammateTradesADeath() {
        XCTAssertEqual(highlights([kill(100, 0, 3), kill(110, 1, 0)]).tradedDeaths, [:], "killed by his own teammate")
        XCTAssertEqual(highlights([kill(100, 0, 3), kill(110, -1, 0)]).tradedDeaths, [:], "died on his own")
        XCTAssertEqual(highlights([kill(100, 0, 3), kill(110, 4, 1)]).tradedDeaths, [:], "another enemy was killed")
    }

    // MARK: - Clutch

    func testLastPlayerAliveWinsAgainstSeveralEnemies() {
        // 2 stays alone against 4 and 5 (3 is already dead) and kills both.
        let result = highlights([kill(10, 0, 3), kill(20, 4, 0), kill(30, 4, 1), kill(40, 2, 4), kill(50, 2, 5)])
        XCTAssertEqual(result.clutchPlayer, 2)
        XCTAssertEqual(result.clutchEnemies, 2, "enemies are counted at the moment the player is left alone")
    }

    func testLostClutchIsNotCounted() {
        let result = highlights([kill(10, 3, 0), kill(20, 3, 1), kill(30, 3, 2)], winner: .ct)
        XCTAssertNil(result.clutchPlayer, "the T player was alone but lost; the CT side had all its players")
    }

    func testOneOnOneIsAClutchOfTheWinnerOnly() {
        let result = highlights(
            [kill(10, 0, 3), kill(20, 0, 4), kill(30, 5, 0), kill(40, 5, 1), kill(50, 5, 2)], winner: .ct
        )
        XCTAssertEqual(result.clutchPlayer, 5)
        XCTAssertEqual(result.clutchEnemies, 3)

        let duel = highlights([kill(10, 3, 0), kill(20, 1, 3), kill(30, 1, 4), kill(40, 5, 1), kill(50, 2, 5)])
        XCTAssertEqual(duel.clutchPlayer, 2)
        XCTAssertEqual(duel.clutchEnemies, 1)
    }

    func testClutchCountsWhenThePlayerDiesButTheBombExplodes() {
        let result = highlights([kill(10, 3, 0), kill(20, 3, 1), kill(4000, 3, 2)], winner: .t)
        XCTAssertEqual(result.clutchPlayer, 2)
        XCTAssertEqual(result.clutchEnemies, 3)
    }

    func testNoClutchWhenTheLastTeammateDiesAsTheRoundEnds() {
        XCTAssertNil(highlights([kill(10, 3, 0), kill(5000, 3, 1)]).clutchPlayer, "nothing is left to win alone")
        XCTAssertNil(highlights([kill(10, 3, 0), kill(5100, -1, 1)]).clutchPlayer, "died after the round")
    }

    func testNoClutchWhenNoEnemiesAreLeft() {
        let result = highlights([kill(10, 0, 3), kill(20, 0, 4), kill(30, 0, 5), kill(40, -1, 0), kill(50, -1, 1)])
        XCTAssertNil(result.clutchPlayer)
    }

    func testNoClutchInAOneOnOneMatchOrWithoutAWinner() {
        XCTAssertNil(highlights([kill(10, 0, 1)], sides: [.t, .ct]).clutchPlayer)
        XCTAssertNil(highlights([kill(10, 3, 0), kill(20, 3, 1)], winner: nil).clutchPlayer)
    }

    // MARK: - Teams

    func testTeamsStayTogetherAfterTheSideSwapAndForLateJoiners() {
        // Player 5 is not in round 1 and joins in round 2, when the teams have already swapped sides:
        // his teammates 3 and 4 started as CT.
        let match = makeMatch([
            makeRound([], sides: [.t, .t, .t, .ct, .ct, nil], number: 1),
            makeRound([], sides: [.ct, .ct, .ct, .t, .t, .t], number: 2),
        ])
        XCTAssertEqual(Scoreboard.startingSides(of: match), [0: .t, 1: .t, 2: .t, 3: .ct, 4: .ct, 5: .ct])
    }

    func testLateJoinerBeforeTheSwapKeepsTheSide() {
        let match = makeMatch([
            makeRound([], sides: [.t, .t, nil, .ct, .ct, .ct], number: 1),
            makeRound([], sides: [.t, .t, .t, .ct, .ct, .ct], number: 2),
        ])
        XCTAssertEqual(Scoreboard.startingSides(of: match)[2], .t)
    }

    func testPlayerWithoutASideIsNotInTheTables() {
        let sides: [Team?] = [.t, .t, .t, .ct, .ct, nil]
        let match = makeMatch([makeRound([], sides: sides)], stats: (0..<6).map { stats($0) })
        XCTAssertEqual(Scoreboard.match(match).flatMap(\.rows).map(\.id).sorted(), [0, 1, 2, 3, 4])
        XCTAssertEqual(Scoreboard.round(match.rounds[0], in: match).flatMap(\.rows).map(\.id).sorted(), [0, 1, 2, 3, 4])
    }

    // MARK: - Tables

    func testMatchTableOrderAndCells() throws {
        var summary = Array(repeating: PlayerRound(), count: 6)
        summary[1].kills = 2
        summary[0].kills = 1
        let rounds = [
            makeRound([kill(10, 1, 3), kill(20, 4, 1), kill(30, 1, 5)], summary: summary, number: 1),
            makeRound([kill(10, 3, 1)], winner: .ct, summary: summary, number: 2),
        ]
        let match = makeMatch(rounds, stats: [
            stats(0, kills: 5, damage: 100), stats(1, kills: 9, damage: 50), stats(2, kills: 5, damage: 200),
            stats(3), stats(4), stats(5),
        ])
        let tables = Scoreboard.match(match)
        XCTAssertEqual(tables.map(\.title), ["Started as T", "Started as CT"])
        XCTAssertEqual(tables[0].rows.map(\.id), [1, 2, 0], "kills first, then damage")

        let cells = try XCTUnwrap(tables[0].rows.first).cells
        XCTAssertEqual(cells[.openingDuels]?.text, "1 : 1")
        XCTAssertEqual(cells[.multiKills]?.text, "2", "two kills are enough, in both rounds")
        XCTAssertEqual(tables[0].rows[2].cells[.multiKills]?.text, "0", "one kill is not")
        XCTAssertEqual(cells[.kast], ScoreboardCell("57.9%", short: "58%"))
        XCTAssertEqual(cells[.kills], ScoreboardCell("9 (2)", short: "9"))
        XCTAssertEqual(cells[.assists], ScoreboardCell("3 (1)", short: "3"))
        XCTAssertEqual(cells[.deaths], ScoreboardCell("4 (0)", short: "4"))
        XCTAssertEqual(tables[1].rows.first { $0.id == 3 }?.cells[.deaths]?.text, "4 (1)", "4 avenged 3 in round 1")
    }

    func testRoundTableUsesTheSidesOfThisRound() throws {
        var summary = Array(repeating: PlayerRound(), count: 6)
        summary[2] = PlayerRound(kills: 2, deaths: 0, assists: 1, damage: 180, headshots: 1, flashAssists: 1, kast: true)
        summary[0] = PlayerRound(kills: 0, deaths: 1, assists: 0, damage: 40, headshots: 0, flashAssists: 0, kast: false)
        let round = makeRound(
            [kill(10, 4, 0), kill(20, 2, 4), kill(30, 5, 1), kill(40, 2, 5), kill(50, 2, 3)],
            winner: .ct, sides: [.ct, .ct, .ct, .t, .t, .t], summary: summary
        )
        let match = makeMatch([makeRound([]), round])
        let tables = Scoreboard.round(round, in: match)
        XCTAssertEqual(tables.map(\.title), ["T", "CT"])
        XCTAssertEqual(tables[1].rows.map(\.id), [2, 0, 1])

        let best = tables[1].rows[0].cells
        XCTAssertEqual(best[.clutches]?.text, "1v2")
        XCTAssertEqual(best[.kast]?.text, "✓")
        XCTAssertEqual(best[.kills]?.text, "2 (1)")
        XCTAssertEqual(best[.assists]?.text, "1 (1)")
        XCTAssertEqual(best[.damage]?.text, "180")
        XCTAssertEqual(best[.openingDuels]?.text, "–")
        let opened = tables[1].rows[1].cells
        XCTAssertEqual(opened[.openingDuels]?.text, "0 : 1")
        XCTAssertEqual(opened[.deaths]?.text, "1 (1)")
        XCTAssertEqual(opened[.kast]?.text, "–")
        XCTAssertNil(best[.multiKills], "the column makes no sense for one round")
    }

    // MARK: - Real match

    /// de_ancient sample. Rounds with a clutch and their winners were found by an independent script and
    /// the rosters are the real ones (Falcons started as CT).
    func testAncientSample() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sample_ancient", withExtension: "json.gz"))
        let match = try MatchModel.decode(from: Data(contentsOf: url).gunzipped())
        let tables = Scoreboard.match(match)
        XCTAssertEqual(tables[0].rows.map(\.name), ["w0nderful", "b1t", "makazze", "iM", "Aleksib"])
        XCTAssertEqual(tables[1].rows.map(\.name), ["kyousuke", "karrigan", "NiKo", "TeSeS", "m0NESY"])

        let clutches = match.rounds.compactMap { round -> String? in
            let highlights = RoundHighlights(round: round, tickRate: match.tickRate)
            guard let player = highlights.clutchPlayer, let name = match.playerName(player) else { return nil }
            return "\(round.number) \(name) 1v\(highlights.clutchEnemies)"
        }
        XCTAssertEqual(clutches, ["7 w0nderful 1v1", "12 b1t 1v1", "17 NiKo 1v3", "20 karrigan 1v2"])

        let wonderful = tables[0].rows[0].cells
        XCTAssertEqual(wonderful[.openingDuels]?.text, "4 : 1")
        XCTAssertEqual(wonderful[.multiKills]?.text, "8")
        XCTAssertEqual(wonderful[.kills]?.text, "27 (7)")
        XCTAssertEqual(wonderful[.deaths]?.text, "14 (5)")
        XCTAssertEqual(wonderful[.kast]?.text, "95.8%")
        XCTAssertEqual(wonderful[.adr]?.text, "92.5")
    }
}
