import XCTest
@testable import CS2Analyzer

/// Player selection on the radar (stage N8): the rules without a screen.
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
            XCTAssertEqual(selection.opacity(forPlayer: other), dim, "player \(other)")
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
        XCTAssertEqual(selection.opacity(forPlayer: 3), dim, "deselected while another one is still selected: 3 is dimmed")
        XCTAssertTrue(selection.isActive)
    }

    func testDeselectingTheLastPlayerEndsTheMode() {
        var selection = PlayerSelection()
        selection.toggle(2)
        selection.toggle(2)
        XCTAssertFalse(selection.isActive, "the clear button disappears")
        XCTAssertEqual(selection.opacity(forPlayer: 5), 1)
    }

    func testClearDeselectsEveryone() {
        var selection = PlayerSelection()
        [1, 4, 8].forEach { selection.toggle($0) }
        selection.clear()
        XCTAssertFalse(selection.isActive)
        XCTAssertEqual(selection, PlayerSelection())
        XCTAssertEqual([1, 4, 8, 0].map(selection.opacity(forPlayer:)), [1, 1, 1, 1])
        selection.clear() // an empty clear is safe
        XCTAssertFalse(selection.isActive)
    }

    func testAnyPlayerIndexCanBeSelectedIncludingDeadOnes() {
        // The selection knows nothing about health: a dead player can be selected, the dimming in the card and on
        // the radar is applied separately (the smaller of the two).
        var selection = PlayerSelection()
        selection.toggle(0)
        XCTAssertTrue(selection.isSelected(0))
        XCTAssertEqual(selection.opacity(forPlayer: 0), 1)
    }
}
