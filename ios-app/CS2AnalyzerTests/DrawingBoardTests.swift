import XCTest
@testable import CS2Analyzer

/// Логика рисования поверх повтора (план III). Ожидаемые координаты посчитаны вручную.
final class DrawingBoardTests: XCTestCase {
    /// Широкая раскладка: панели 100 по бокам, радар 400×400, управление под радаром.
    private let wide = DrawingLayout(
        isWide: true,
        frames: [
            .ctPanel: CGRect(x: 0, y: 0, width: 100, height: 500),
            .radar: CGRect(x: 110, y: 0, width: 400, height: 400),
            .tPanel: CGRect(x: 520, y: 0, width: 100, height: 500),
        ],
        controls: CGRect(x: 110, y: 420, width: 400, height: 80)
    )
    /// Узкая: панели полосами, радар 200×200 в другом месте.
    private let narrow = DrawingLayout(
        isWide: false,
        frames: [
            .ctPanel: CGRect(x: 0, y: 0, width: 300, height: 60),
            .radar: CGRect(x: 50, y: 70, width: 200, height: 200),
            .tPanel: CGRect(x: 0, y: 400, width: 300, height: 60),
        ],
        controls: CGRect(x: 0, y: 300, width: 300, height: 80)
    )

    private func drawLine(on board: DrawingBoard, from start: CGPoint, to end: CGPoint) {
        board.begin(at: start, in: wide)
        board.move(to: end, in: wide)
        board.end()
    }

    // MARK: - Привязка и координаты

    func testRadarStrokeKeepsItsMapPositionAndRelativeWidthInAnotherLayout() throws {
        let board = DrawingBoard()
        board.style.width = 8
        // Радар: (210, 100) это четверть ширины от угла, (310, 200) — половина.
        drawLine(on: board, from: CGPoint(x: 210, y: 100), to: CGPoint(x: 310, y: 200))
        let element = try XCTUnwrap(board.elements.first)

        let same = try XCTUnwrap(element.resolved(in: wide))
        XCTAssertEqual(same.points, [CGPoint(x: 210, y: 100), CGPoint(x: 310, y: 200)])
        XCTAssertEqual(same.width, 8, accuracy: 0.001)

        let rotated = try XCTUnwrap(element.resolved(in: narrow))
        XCTAssertEqual(rotated.points, [CGPoint(x: 100, y: 120), CGPoint(x: 150, y: 170)])
        XCTAssertEqual(rotated.width, 4, accuracy: 0.001)
    }

    func testPanelStrokeIsVisibleOnlyInItsOwnLayoutAndWhileThePanelIsShown() throws {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 530, y: 20), to: CGPoint(x: 570, y: 60))
        let element = try XCTUnwrap(board.elements.first)
        XCTAssertEqual(element.anchor.region, .tPanel)
        XCTAssertNotNil(element.resolved(in: wide))
        XCTAssertNil(element.resolved(in: narrow))

        var hidden = wide
        hidden.frames[.tPanel] = nil
        XCTAssertNil(element.resolved(in: hidden))
        XCTAssertNotNil(element.resolved(in: wide), "панель вернулась — рисунок вернулся")
    }

    func testStrokeStaysAnchoredToTheRegionWhereItStarted() throws {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 50, y: 50), to: CGPoint(x: 300, y: 50))
        let element = try XCTUnwrap(board.elements.first)
        XCTAssertEqual(element.anchor.region, .ctPanel)
        XCTAssertEqual(element.resolved(in: wide)?.points.last, CGPoint(x: 300, y: 50))
    }

    func testGapBetweenRegionsBelongsToTheRadar() {
        XCTAssertEqual(wide.anchor(at: CGPoint(x: 105, y: 10))?.region, .radar)
        XCTAssertEqual(wide.anchor(at: CGPoint(x: 300, y: 410))?.region, .radar)
    }

    func testStrokeDoesNotStartOnTheControlsOrWithoutARadar() {
        let board = DrawingBoard()
        board.begin(at: CGPoint(x: 200, y: 450), in: wide)
        XCTAssertFalse(board.isStroking)
        board.begin(at: CGPoint(x: 200, y: 50), in: DrawingLayout(isWide: true, frames: [:], controls: nil))
        XCTAssertFalse(board.isStroking)
        board.end()
        XCTAssertTrue(board.isEmpty)
        XCTAssertFalse(board.canUndo)
    }

    // MARK: - Штрих

    func testStyleIsFixedWhenTheStrokeStarts() {
        let board = DrawingBoard()
        board.style = DrawingStyle(color: .green, opacity: 0.4, width: 10)
        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        board.style = DrawingStyle(color: .white, opacity: 1, width: 2)
        XCTAssertEqual(board.elements[0].color, .green)
        XCTAssertEqual(board.elements[0].opacity, 0.4)
        XCTAssertEqual(board.elements[0].width, 10.0 / 400, accuracy: 0.0001)
    }

    func testTooClosePointsAreSkipped() {
        let board = DrawingBoard()
        board.begin(at: CGPoint(x: 200, y: 50), in: wide)
        board.move(to: CGPoint(x: 201, y: 50), in: wide)
        XCTAssertEqual(board.current?.points.count, 1)
        board.move(to: CGPoint(x: 202, y: 50), in: wide)
        XCTAssertEqual(board.current?.points.count, 2)
    }

    func testTouchWithoutMovementLeavesADot() {
        let board = DrawingBoard()
        board.begin(at: CGPoint(x: 200, y: 50), in: wide)
        board.end()
        XCTAssertEqual(board.elements.map(\.points.count), [1])
        XCTAssertTrue(board.canUndo)
    }

    func testInterruptedGestureKeepsALineButDropsASingleTouch() {
        let board = DrawingBoard()
        board.begin(at: CGPoint(x: 200, y: 50), in: wide)
        board.interrupt()
        XCTAssertTrue(board.isEmpty)
        XCTAssertFalse(board.canUndo)
        XCTAssertFalse(board.isStroking)

        board.begin(at: CGPoint(x: 200, y: 50), in: wide)
        board.move(to: CGPoint(x: 240, y: 50), in: wide)
        board.interrupt()
        XCTAssertEqual(board.elements.count, 1)
        board.interrupt()
        XCTAssertEqual(board.elements.count, 1, "повторное прерывание ничего не меняет")
    }

    // MARK: - Отмена и очистка

    func testUndoGoesBackStepByStepToAnEmptyBoard() {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        let first = board.elements
        drawLine(on: board, from: CGPoint(x: 200, y: 90), to: CGPoint(x: 250, y: 90))
        XCTAssertEqual(board.elements.count, 2)

        board.undo()
        XCTAssertEqual(board.elements, first, "снят последний штрих, а не первый")
        board.undo()
        XCTAssertTrue(board.isEmpty)
        XCTAssertFalse(board.canUndo)
        board.undo()
        XCTAssertTrue(board.isEmpty)
    }

    func testClearIsOneUndoableStep() {
        let board = DrawingBoard()
        board.clear()
        XCTAssertFalse(board.canUndo, "очистка пустого экрана не шаг")

        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        drawLine(on: board, from: CGPoint(x: 200, y: 90), to: CGPoint(x: 250, y: 90))
        let before = board.elements
        board.clear()
        XCTAssertTrue(board.isEmpty)
        board.undo()
        XCTAssertEqual(board.elements, before)
    }

    func testUndoAndClearAreUnavailableDuringAStroke() {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        board.begin(at: CGPoint(x: 200, y: 90), in: wide)
        XCTAssertFalse(board.canUndo)
        XCTAssertFalse(board.canClear)
        board.undo()
        board.clear()
        XCTAssertEqual(board.elements.count, 1)
        XCTAssertTrue(board.isStroking)
    }

    func testResetDropsTheDrawingAndTheSteps() {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        board.begin(at: CGPoint(x: 200, y: 90), in: wide)
        board.reset()
        XCTAssertTrue(board.isEmpty)
        XCTAssertFalse(board.isStroking)
        XCTAssertFalse(board.canUndo)
    }
}
