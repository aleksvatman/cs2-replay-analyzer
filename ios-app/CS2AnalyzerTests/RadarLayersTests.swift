import XCTest
@testable import CS2Analyzer

final class RadarLayersTests: XCTestCase {
    func testDefaultsShowEverythingForAllTeams() {
        let layers = RadarLayers.default
        XCTAssertTrue(layers.grenades && layers.bomb && layers.kills && layers.labels && layers.panels)
        XCTAssertEqual(layers.team, .all)
    }

    // ---- фильтр команды ----------------------------------------------------------------------------

    func testTeamFilterIncludes() {
        XCTAssertTrue(TeamFilter.all.includes(.t) && TeamFilter.all.includes(.ct) && TeamFilter.all.includes(nil))
        XCTAssertTrue(TeamFilter.t.includes(.t))
        XCTAssertFalse(TeamFilter.t.includes(.ct) || TeamFilter.t.includes(nil))
        XCTAssertTrue(TeamFilter.ct.includes(.ct))
        XCTAssertFalse(TeamFilter.ct.includes(.t) || TeamFilter.ct.includes(nil))
    }

    // ---- игроки ------------------------------------------------------------------------------------

    func testShowsPlayerFollowsTheTeamFilterAndNeverShowsUnknownTeams() {
        var layers = RadarLayers.default
        XCTAssertTrue(layers.showsPlayer(team: .t))
        XCTAssertTrue(layers.showsPlayer(team: .ct))
        XCTAssertFalse(layers.showsPlayer(team: nil), "игрок без стороны в раунде не рисуется даже при «все»")

        layers.team = .t
        XCTAssertTrue(layers.showsPlayer(team: .t))
        XCTAssertFalse(layers.showsPlayer(team: .ct))

        layers.team = .ct
        XCTAssertFalse(layers.showsPlayer(team: .t))
        XCTAssertTrue(layers.showsPlayer(team: .ct))
    }

    // ---- гранаты -----------------------------------------------------------------------------------

    func testShowsGrenade() {
        var layers = RadarLayers.default
        XCTAssertTrue(layers.showsGrenade(throwerTeam: .t))
        XCTAssertTrue(layers.showsGrenade(throwerTeam: nil), "при «все» граната неизвестного бросающего видна")

        layers.team = .ct
        XCTAssertTrue(layers.showsGrenade(throwerTeam: .ct))
        XCTAssertFalse(layers.showsGrenade(throwerTeam: .t))
        XCTAssertFalse(layers.showsGrenade(throwerTeam: nil))

        layers.grenades = false
        XCTAssertFalse(layers.showsGrenade(throwerTeam: .ct), "выключенный слой скрывает всё, что бы ни выбрала команда")
        layers.team = .all
        XCTAssertFalse(layers.showsGrenade(throwerTeam: .t))
    }

    // ---- убийства ----------------------------------------------------------------------------------

    func testShowsKillWithAllTeams() {
        let layers = RadarLayers.default
        XCTAssertTrue(layers.showsKill(killerTeam: .t, victimTeam: .ct))
        XCTAssertTrue(layers.showsKill(killerTeam: nil, victimTeam: nil), "при «все» фильтр ничего не прячет")
    }

    func testShowsKillWithATeamFilterKeepsKillsBetweenTheTeams() {
        var layers = RadarLayers.default
        layers.team = .ct
        XCTAssertTrue(layers.showsKill(killerTeam: .ct, victimTeam: .t), "убийца виден")
        XCTAssertTrue(layers.showsKill(killerTeam: .t, victimTeam: .ct), "жертва видна")
        XCTAssertTrue(layers.showsKill(killerTeam: .ct, victimTeam: .ct))
        XCTAssertFalse(layers.showsKill(killerTeam: .t, victimTeam: .t), "оба скрыты")
        XCTAssertFalse(layers.showsKill(killerTeam: nil, victimTeam: .t), "мир убил скрытого")
        XCTAssertTrue(layers.showsKill(killerTeam: nil, victimTeam: .ct), "мир убил видимого")
    }

    func testShowsKillIsOffWhenTheLayerIsOff() {
        var layers = RadarLayers.default
        layers.kills = false
        XCTAssertFalse(layers.showsKill(killerTeam: .t, victimTeam: .ct))
    }

    // ---- бомба, подписи, панели --------------------------------------------------------------------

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

    func testShowsPanel() {
        var layers = RadarLayers.default
        XCTAssertTrue(layers.showsPanel(for: .t) && layers.showsPanel(for: .ct))

        layers.team = .t
        XCTAssertTrue(layers.showsPanel(for: .t))
        XCTAssertFalse(layers.showsPanel(for: .ct))

        layers.panels = false
        XCTAssertFalse(layers.showsPanel(for: .t))
    }

    // ---- кодирование -------------------------------------------------------------------------------

    func testCodableRoundTrip() throws {
        var layers = RadarLayers.default
        layers.grenades = false
        layers.kills = false
        layers.team = .ct

        let decoded = try JSONDecoder().decode(RadarLayers.self, from: JSONEncoder().encode(layers))

        XCTAssertEqual(decoded, layers)
    }

    func testMissingKeysFallBackToDefaultsWithoutResettingTheOthers() throws {
        // Как если бы настройки сохранила старая версия, где ещё не было слоя «панели».
        let json = #"{"grenades": false, "team": "t"}"#.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(RadarLayers.self, from: json)

        XCTAssertFalse(decoded.grenades)
        XCTAssertEqual(decoded.team, .t)
        XCTAssertTrue(decoded.panels, "недостающий слой — по умолчанию")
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
    /// Свой набор `UserDefaults` на каждый тест: ни общего состояния, ни влияния на настоящие
    /// настройки приложения.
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

        XCTAssertEqual(RadarLayersStore(defaults: defaults).load(), layers, "как после перезапуска приложения")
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
        defaults.set(Data("не json".utf8), forKey: RadarLayersStore.key)
        XCTAssertEqual(RadarLayersStore(defaults: defaults).load(), .default)

        defaults.set("строка вместо данных", forKey: RadarLayersStore.key)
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
