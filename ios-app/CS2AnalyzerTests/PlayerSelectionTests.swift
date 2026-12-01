import XCTest
@testable import CS2Analyzer

/// Выбор игроков на радаре (этап N8): правила без экрана.
final class PlayerSelectionTests: XCTestCase {
    private let dim = RadarLayers.dimmedOpacity

    func testNothingSelectedMeansNobodyIsDimmed() {
        let selection = PlayerSelection()
        XCTAssertFalse(selection.isActive)
        for player in 0..<10 { XCTAssertEqual(selection.opacity(forPlayer: player), 1) }
    }

    func testSelectingOnePlayerDimsEveryoneElse() {
        var selection = PlayerSelection()
        selection.toggle(3)
        XCTAssertTrue(selection.isActive)
        XCTAssertTrue(selection.isSelected(3))
        XCTAssertEqual(selection.opacity(forPlayer: 3), 1)
        for other in [0, 1, 2, 4, 9] {
            XCTAssertFalse(selection.isSelected(other))
            XCTAssertEqual(selection.opacity(forPlayer: other), dim, "игрок \(other)")
        }
    }

    func testTappingADimmedPlayerAddsItToTheSelection() {
        var selection = PlayerSelection()
        selection.toggle(3)
        selection.toggle(7)
        XCTAssertEqual([3, 7].map(selection.opacity(forPlayer:)), [1, 1])
        XCTAssertEqual(selection.opacity(forPlayer: 5), dim)
    }

    func testTappingASelectedPlayerDeselectsOnlyIt() {
        var selection = PlayerSelection()
        selection.toggle(3)
        selection.toggle(7)
        selection.toggle(3)
        XCTAssertFalse(selection.isSelected(3))
        XCTAssertTrue(selection.isSelected(7))
        XCTAssertEqual(selection.opacity(forPlayer: 3), dim, "снят выбор, а выбранный остался: 3 приглушён")
        XCTAssertTrue(selection.isActive)
    }

    func testDeselectingTheLastPlayerEndsTheMode() {
        var selection = PlayerSelection()
        selection.toggle(2)
        selection.toggle(2)
        XCTAssertFalse(selection.isActive, "кнопка сброса исчезает")
        XCTAssertEqual(selection.opacity(forPlayer: 5), 1)
    }

    func testClearDeselectsEveryone() {
        var selection = PlayerSelection()
        [1, 4, 8].forEach { selection.toggle($0) }
        selection.clear()
        XCTAssertFalse(selection.isActive)
        XCTAssertEqual(selection, PlayerSelection())
        XCTAssertEqual([1, 4, 8, 0].map(selection.opacity(forPlayer:)), [1, 1, 1, 1])
        selection.clear() // пустой сброс безопасен
        XCTAssertFalse(selection.isActive)
    }

    func testAnyPlayerIndexCanBeSelectedIncludingDeadOnes() {
        // Выбор не знает о здоровье: мёртвого игрока выбрать можно, приглушение в карточке и на радаре
        // накладывается отдельно (меньшее из двух).
        var selection = PlayerSelection()
        selection.toggle(0)
        XCTAssertTrue(selection.isSelected(0))
        XCTAssertEqual(selection.opacity(forPlayer: 0), 1)
    }
}
