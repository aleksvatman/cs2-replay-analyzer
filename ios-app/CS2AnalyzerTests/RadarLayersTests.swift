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

    // ---- прозрачность вместо скрытия ---------------------------------------------------------------

    private let dimmed = RadarLayers.dimmedOpacity

    func testDimmedOpacityIsAlmostInvisibleButNotZero() {
        XCTAssertGreaterThan(dimmed, 0, "команда вне фильтра остаётся видна")
        XCTAssertLessThan(dimmed, 0.3, "но почти незаметна")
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

    // ---- игроки ------------------------------------------------------------------------------------

    func testPlayerOpacityDimsTheOtherTeamAndNeverDrawsUnknownTeams() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.playerOpacity(team: .t), 1)
        XCTAssertEqual(layers.playerOpacity(team: .ct), 1)
        XCTAssertNil(layers.playerOpacity(team: nil), "игрок без стороны в раунде не рисуется даже при «все»")

        layers.team = .t
        XCTAssertEqual(layers.playerOpacity(team: .t), 1)
        XCTAssertEqual(layers.playerOpacity(team: .ct), dimmed, "другая команда не пропадает, а приглушается")
        XCTAssertNil(layers.playerOpacity(team: nil))

        layers.team = .ct
        XCTAssertEqual(layers.playerOpacity(team: .t), dimmed)
        XCTAssertEqual(layers.playerOpacity(team: .ct), 1)
    }

    // ---- гранаты -----------------------------------------------------------------------------------

    func testGrenadeOpacity() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .t), 1)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: nil), 1, "при «все» граната неизвестного бросающего видна")

        layers.team = .ct
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .ct), 1)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: .t), dimmed)
        XCTAssertEqual(layers.grenadeOpacity(throwerTeam: nil), dimmed)

        layers.grenades = false
        XCTAssertNil(layers.grenadeOpacity(throwerTeam: .ct), "выключенный слой убирает гранаты полностью")
        layers.team = .all
        XCTAssertNil(layers.grenadeOpacity(throwerTeam: .t))
    }

    // ---- убийства ----------------------------------------------------------------------------------

    func testKillOpacityWithAllTeams() {
        let layers = RadarLayers.default
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .ct), 1)
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: nil), 1, "при «все» ничего не приглушается")
    }

    func testKillOpacityWithATeamFilterKeepsKillsBetweenTheTeamsBright() {
        var layers = RadarLayers.default
        layers.team = .ct
        XCTAssertEqual(layers.killOpacity(killerTeam: .ct, victimTeam: .t), 1, "убийца выбран")
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .ct), 1, "жертва выбрана")
        XCTAssertEqual(layers.killOpacity(killerTeam: .ct, victimTeam: .ct), 1)
        XCTAssertEqual(layers.killOpacity(killerTeam: .t, victimTeam: .t), dimmed, "оба из приглушённой команды")
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: .t), dimmed, "мир убил приглушённого")
        XCTAssertEqual(layers.killOpacity(killerTeam: nil, victimTeam: .ct), 1, "мир убил выбранного")
    }

    func testKillOpacityIsNilWhenTheLayerIsOff() {
        var layers = RadarLayers.default
        layers.kills = false
        XCTAssertNil(layers.killOpacity(killerTeam: .t, victimTeam: .ct))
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

    func testPanelOpacity() {
        var layers = RadarLayers.default
        XCTAssertEqual(layers.panelOpacity(for: .t), 1)
        XCTAssertEqual(layers.panelOpacity(for: .ct), 1)

        layers.team = .t
        XCTAssertEqual(layers.panelOpacity(for: .t), 1)
        XCTAssertEqual(layers.panelOpacity(for: .ct), dimmed, "панель другой команды остаётся, но приглушена")

        layers.panels = false
        XCTAssertNil(layers.panelOpacity(for: .t), "выключенный слой убирает панели полностью")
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
