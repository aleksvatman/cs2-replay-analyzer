import XCTest
@testable import CS2Analyzer

final class MatchModelTests: XCTestCase {
    private func loadMatch(resource: String) throws -> MatchModel {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: resource, withExtension: "json.gz"))
        let gzipped = try Data(contentsOf: url)
        let json = try gzipped.gunzipped()
        return try MatchModel.decode(from: json)
    }

    /// Test on the parser's reference (`samples/test_demo.expected.json.gz`): decoding does not
    /// fail and the top-level invariants of the format (`docs/format.md`) hold.
    func testDecodesReferenceMatch() throws {
        let match = try loadMatch(resource: "test_demo.expected")

        XCTAssertEqual(match.schemaVersion, 1)
        XCTAssertEqual(match.map, "de_mirage")
        XCTAssertEqual(match.tickRate, 64)
        XCTAssertFalse(match.players.isEmpty)
        XCTAssertFalse(match.weapons.isEmpty)
        XCTAssertFalse(match.rounds.isEmpty)
        XCTAssertEqual(match.stats.perPlayer.count, match.players.count)

        for round in match.rounds {
            XCTAssertEqual(round.teams.count, match.players.count)
            XCTAssertEqual(round.tracks.count, match.players.count)
            XCTAssertEqual(round.summary.count, match.players.count)
            for track in round.tracks {
                XCTAssertEqual(track.x.count, round.ticks.count)
                XCTAssertEqual(track.y.count, round.ticks.count)
                XCTAssertEqual(track.z.count, round.ticks.count)
                XCTAssertEqual(track.yaw.count, round.ticks.count)
                XCTAssertEqual(track.pitch.count, round.ticks.count)
                XCTAssertEqual(track.hp.count, round.ticks.count)
                XCTAssertEqual(track.money.count, round.ticks.count)
            }
            for grenade in round.grenades {
                XCTAssertEqual(grenade.ticks.count, grenade.x.count)
                XCTAssertEqual(grenade.ticks.count, grenade.y.count)
                XCTAssertEqual(grenade.ticks.count, grenade.z.count)
            }
        }
    }

    /// Decodes the bomb, grenades, events and statistics in a round that has all of them
    /// (bomb plant, kills, a grenade with a smoke/fire area).
    func testDecodesRoundDetails() throws {
        let match = try loadMatch(resource: "test_demo.expected")
        let plantedRound = try XCTUnwrap(match.rounds.first { $0.bomb.plantTick != nil })

        XCTAssertNotNil(plantedRound.bomb.x)
        XCTAssertNotNil(plantedRound.bomb.planter)

        let roundWithKill = try XCTUnwrap(match.rounds.first { !$0.events.kills.isEmpty })
        let kill = try XCTUnwrap(roundWithKill.events.kills.first)
        XCTAssertGreaterThanOrEqual(kill.tick, roundWithKill.startTick)

        if let areaGrenade = match.rounds.flatMap(\.grenades).first(where: { $0.area != nil }) {
            XCTAssertTrue(areaGrenade.type == .smoke || areaGrenade.type == .fire)
        }
    }

    /// A `schemaVersion` other than the supported one must be rejected, not silently accepted.
    func testRejectsUnsupportedSchemaVersion() {
        let json = """
        {"schemaVersion":2,"map":"de_dust2","tickRate":64,"players":[],"weapons":[],"rounds":[],"stats":{"perPlayer":[]}}
        """.data(using: .utf8)!

        XCTAssertThrowsError(try MatchModel.decode(from: json)) { error in
            guard case MatchModelError.unsupportedSchemaVersion(let version) = error else {
                XCTFail("unexpected error: \(error)")
                return
            }
            XCTAssertEqual(version, 2)
        }
    }

    /// Measures the time and memory of decoding a full match (stage I1): the full JSON
    /// (`samples/natus-vincere-vs-falcons-m1-ancient.dem`, a 410 MB demo parsed beforehand
    /// with the `parse` command from `CLAUDE.md`) is not in `samples/`, only the compressed result
    /// is in the test resources. The numbers are printed to the test log, not to `docs/measurements.md`
    /// (that file belongs to the parser/server).
    func testDecodeFullMatchPerformanceAndMemory() throws {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "full_match", withExtension: "json.gz"))
        let gzipped = try Data(contentsOf: url)
        let json = try gzipped.gunzipped()

        let memoryBefore = residentMemoryBytes()
        let start = CFAbsoluteTimeGetCurrent()
        let match = try MatchModel.decode(from: json)
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        let memoryAfter = residentMemoryBytes()

        XCTAssertFalse(match.rounds.isEmpty)
        let deltaMB = Double(memoryAfter - memoryBefore) / 1_048_576
        let jsonMB = Double(json.count) / 1_048_576
        let line = "[I1] decoding a full match: JSON \(String(format: "%.1f", jsonMB)) MB, "
            + "rounds \(match.rounds.count), time \(String(format: "%.2f", elapsed)) s, "
            + "memory +\(String(format: "%.1f", deltaMB)) MB (resident), "
            + "total resident \(String(format: "%.1f", Double(memoryAfter) / 1_048_576)) MB"
        print(line)
        // On the simulator `print` does not always reach the xcodebuild log; it is copied to a file
        // to get the number after the run (an ad hoc measurement, not a part of CI).
        try? line.write(
            toFile: NSTemporaryDirectory() + "cs2_decode_measurement.txt",
            atomically: true, encoding: .utf8
        )
    }
}
