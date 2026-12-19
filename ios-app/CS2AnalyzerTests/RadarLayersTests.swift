import XCTest
@testable import CS2Analyzer

final class RadarLayersTests: XCTestCase {
    func testDefaultsShowEverythingForAllTeams() {
        let layers = RadarLayers.default
        XCTAssertTrue(layers.grenades && layers.bomb && layers.kills && layers.labels && layers.panels)
        XCTAssertEqual(layers.team, .all)
    }

    // ---- team filter -------------------------------------------------------------------------------

    func testTeamFilterIncludes() {
        XCTAssertTrue(TeamFilter.all.includes(.t) && TeamFilter.all.includes(.ct) && TeamFilter.all.includes(nil))
        XCTAssertTrue(TeamFilter.t.includes(.t))
        XCTAssertFalse(TeamFilter.t.includes(.ct) || TeamFilter.t.includes(nil))
        XCTAssertTrue(TeamFilter.ct.includes(.ct))
        XCTAssertFalse(TeamFilter.ct.includes(.t) || TeamFilter.ct.includes(nil))
    }

    // ---- dimming instead of hiding -----------------------------------------------------------------

    private let dimmed = RadarLayers.dimmedOpacity

    func testDimmedOpacityIsAlmostInvisibleButNotZero() {
        XCTAssertGreaterThan(dimmed, 0, "a team outside the filter stays visible")
        XCTAssertLessThan(dimmed, 0.3, "but barely noticeable")
    }

    func testOpacityByTeam() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.opacity(forTeam: .t), 1)
        XCTAssertEqual(layers.opacity(forTeam: .ct), 1)
        XCTAssertEqual(layers.opacity(forTeam: nil), 1)

        layers.team = .t
        XCTAssertEqual(layers.opacity(forTeam: .t), 1)
        XCTAssertEqual(layers.opacity(forTeam: .ct), dimmed)
        XCTAssertEqual(layers.opacity(forTeam: nil), dimmed)

        layers.team = .ct
        XCTAssertEqual(layers.opacity(forTeam: .t), dimmed)
        XCTAssertEqual(layers.opacity(forTeam: .ct), 1)
    }

    // ---- players -----------------------------------------------------------------------------------

    func testPlayerOpacityDimsTheOtherTeamAndNeverDrawsUnknownTeams() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.playerOpacity(team: .t), 1)
        XCTAssertEqual(layers.playerOpacity(team: .ct), 1)
        XCTAssertNil(layers.playerOpacity(team: nil), "a player without a side in the round is not drawn even with \"all\"")

        layers.team = .t
        XCTAssertEqual(layers.playerOpacity(team: .t), 1)
        XCTAssertEqual(layers.playerOpacity(team: .ct), dimmed, "the other team does not vanish, it is dimmed")
        XCTAssertNil(layers.playerOpacity(team: nil))

        layers.team = .ct
        XCTAssertEqual(layers.playerOpacity(team: .t), dimmed)
        XCTAssertEqual(layers.playerOpacity(team: .ct), 1)
    }

    // ---- grenades ----------------------------------------------------------------------------------

    func testGrenadeOpacity() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .t), 1)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: nil), 1, "with \"all\" a grenade of an unknown thrower is visible")

        layers.team = .ct
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .ct), 1)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .t), dimmed)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: nil), dimmed)

        layers.grenades = false
        XCTAssertNil(layers.grenadeOpacity(throwerTeam: .ct), "a switched off layer removes the grenades completely")
        layers.team = .all
        XCTAssertNil(layers.grenadeOpacity(throwerTeam: .t))
    }

    // ---- kills -------------------------------------------------------------------------------------

    func testKillOpacityWithAllTeams() {
        let layers = RadarLayers.default
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .ct), 1)
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: nil), 1, "with \"all\" nothing is dimmed")
    }

    func testKillOpacityWithATeamFilterKeepsKillsBetweenTheTeamsBright() {
        var layers = RadarLayers.default
        layers.team = .ct
        XCTAssertEqual(layers.killOpacity(killerTeam: .ct, victimTeam: .t), 1, "the killer is chosen")
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .ct), 1, "the victim is chosen")
        XCTAssertEqual(layers.killOpacity(killerTeam: .ct, victimTeam: .ct), 1)
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .t), dimmed, "both are from the dimmed team")
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: .t), dimmed, "the world killed a dimmed player")
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: .ct), 1, "the world killed a chosen player")
    }

    func testKillOpacityIsNilWhenTheLayerIsOff() {
        var layers = RadarLayers.default
        layers.kills = false
        XCTAssertNil(layers.killOpacity(killerTeam: .t, victimTeam: .ct))
    }

    // ---- bomb, labels, panels ----------------------------------------------------------------------

    func testBombAndLabelsFollowTheirOwnFlagsNotTheTeamFilter() {
        var layers = RadarLayers.default
        layers.team = .t
        XCTAssertTrue(layers.showsBomb())
        XCTAssertTrue(layers.showsLabels())

        layers.bomb = false
        layers.labels = false
        XCTAssertFalse(layers.showsBomb())
        XCTAssertFalse(layers.showsLabels())
    }

    func testPanelOpacity() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.panelOpacity(for: .t), 1)
        XCTAssertEqual(layers.panelOpacity(for: .ct), 1)

        layers.team = .t
        XCTAssertEqual(layers.panelOpacity(for: .t), 1)
        XCTAssertEqual(layers.panelOpacity(for: .ct), dimmed, "the panel of the other team stays but is dimmed")

        layers.panels = false
        XCTAssertNil(layers.panelOpacity(for: .t), "a switched off layer removes the panels completely")
    }

    // ---- encoding ----------------------------------------------------------------------------------

    func testCodableRoundTrip() throws {
        var layers = RadarLayers.default
        layers.grenades = false
        layers.kills = false
        layers.team = .ct

        let decoded = try JSONDecoder().decode(RadarLayers.self, from: JSONEncoder().encode(layers))

        XCTAssertEqual(decoded, layers)
    }

    func testMissingKeysFallBackToDefaultsWithoutResettingTheOthers() throws {
        // As if the settings were saved by an old version without the "panels" layer.
        let json = #"{"grenades": false, "team": "t"}"#.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(RadarLayers.self, from: json)

        XCTAssertFalse(decoded.grenades)
        XCTAssertEqual(decoded.team, .t)
        XCTAssertTrue(decoded.panels, "a missing layer gets the default value")
        XCTAssertTrue(decoded.bomb && decoded.kills && decoded.labels)
        XCTAssertEqual(try JSONDecoder().decode(RadarLayers.self, from: Data("{}".utf8)), .default)
    }

    func testUnknownKeysAreIgnoredAndWrongTypesFail() throws {
        let extra = #"{"labels": false, "futureLayer": true}"#.data(using: .utf8)!
        XCTAssertFalse(try JSONDecoder().decode(RadarLayers.self, from: extra).labels)

        let wrongType = #"{"labels": "no"}"#.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(RadarLayers.self, from: wrongType))
        let unknownTeam = #"{"team": "spectator"}"#.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(RadarLayers.self, from: unknownTeam))
    }
}

final class RadarLayersStoreTests: XCTestCase {
    /// Every test has its own `UserDefaults` suite: no shared state and no effect on the real
    /// app settings.
    private func makeDefaults() -> UserDefaults {
        let name = "radar-layers-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    func testEmptyStoreLoadsDefaults() {
        XCTAssertEqual(RadarLayersStore(defaults: makeDefaults()).load(), .default)
    }

    func testSavedLayersSurviveANewStoreInstance() {
        let defaults = makeDefaults()
        var layers = RadarLayers.default
        layers.labels = false
        layers.team = .t
        RadarLayersStore(defaults: defaults).save(layers)

        XCTAssertEqual(RadarLayersStore(defaults: defaults).load(), layers, "as after an app restart")
    }

    func testLaterSaveReplacesTheEarlierOne() {
        let store = RadarLayersStore(defaults: makeDefaults())
        var layers = RadarLayers.default
        layers.bomb = false
        store.save(layers)
        store.save(.default)

        XCTAssertEqual(store.load(), .default)
    }

    func testCorruptedDataFallsBackToDefaultsInsteadOfFailing() {
        let defaults = makeDefaults()
        defaults.set(Data("not json".utf8), forKey: RadarLayersStore.key)
        XCTAssertEqual(RadarLayersStore(defaults: defaults).load(), .default)

        defaults.set("a string instead of data", forKey: RadarLayersStore.key)
        XCTAssertEqual(RadarLayersStore(defaults: defaults).load(), .default)
    }

    func testStoresWithSeparateDefaultsAreIndependent() {
        let a = RadarLayersStore(defaults: makeDefaults())
        let b = RadarLayersStore(defaults: makeDefaults())
        var layers = RadarLayers.default
        layers.kills = false
        a.save(layers)

        XCTAssertEqual(b.load(), .default)
    }
}
