import XCTest
@testable import CS2Analyzer

/// Logic of drawing over the replay (plan III). The expected coordinates are counted by hand.
final class DrawingBoardTests: XCTestCase {
    /// Wide layout: panels of 100 on both sides, the radar is 400×400, the controls are below the radar.
    private let wide = DrawingLayout(
        isWide: true,
        frames: [
            .ctPanel: CGRect(x: 0, y: 0, width: 100, height: 500),
            .radar: CGRect(x: 110, y: 0, width: 400, height: 400),
            .tPanel: CGRect(x: 520, y: 0, width: 100, height: 500),
        ],
        controls: CGRect(x: 110, y: 420, width: 400, height: 80)
    )
    /// Narrow layout: panels as strips, the radar is 200×200 in another place.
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

    // MARK: - Anchor and coordinates

    func testRadarStrokeKeepsItsMapPositionAndRelativeWidthInAnotherLayout() throws {
        let board = DrawingBoard()
        board.style.width = 8
        // Radar: (210, 100) is a quarter of the width from the corner, (310, 200) is a half.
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
        XCTAssertNotNil(element.resolved(in: wide), "the panel is back, so the drawing is back")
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

    // MARK: - Stroke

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
        XCTAssertEqual(board.elements.count, 1, "a repeated interruption changes nothing")
    }

    // MARK: - Undo and clear

    func testUndoGoesBackStepByStepToAnEmptyBoard() {
        let board = DrawingBoard()
        drawLine(on: board, from: CGPoint(x: 200, y: 50), to: CGPoint(x: 250, y: 50))
        let first = board.elements
        drawLine(on: board, from: CGPoint(x: 200, y: 90), to: CGPoint(x: 250, y: 90))
        XCTAssertEqual(board.elements.count, 2)

        board.undo()
        XCTAssertEqual(board.elements, first, "the last stroke is undone, not the first")
        board.undo()
        XCTAssertTrue(board.isEmpty)
        XCTAssertFalse(board.canUndo)
        board.undo()
        XCTAssertTrue(board.isEmpty)
    }

    func testClearIsOneUndoableStep() {
        let board = DrawingBoard()
        board.clear()
        XCTAssertFalse(board.canUndo, "clearing an empty screen is not a step")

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

    // MARK: - Shapes

    private func drag(_ tool: DrawingTool, on board: DrawingBoard, _ points: [(CGFloat, CGFloat)]) {
        board.tool = tool
        board.begin(at: CGPoint(x: points[0].0, y: points[0].1), in: wide)
        for point in points.dropFirst() { board.move(to: CGPoint(x: point.0, y: point.1), in: wide) }
        board.end()
    }

    private func screenPoints(_ element: DrawingElement) -> [CGPoint] {
        (element.resolved(in: wide)?.points ?? []).map { CGPoint(x: $0.x.rounded(), y: $0.y.rounded()) }
    }

    func testLineKeepsOnlyItsEnds() {
        let board = DrawingBoard()
        drag(.line, on: board, [(200, 50), (230, 300), (300, 80)])
        XCTAssertEqual(screenPoints(board.elements[0]), [CGPoint(x: 200, y: 50), CGPoint(x: 300, y: 80)])
    }

    func testSquareAndCircleHaveEqualSidesInEveryDirection() {
        // From (300, 200): the larger offset is 60, the smaller is 20, so the side is 60 towards the finger.
        let cases: [((CGFloat, CGFloat), CGRect)] = [
            ((360, 220), CGRect(x: 300, y: 200, width: 60, height: 60)),
            ((280, 260), CGRect(x: 240, y: 200, width: 60, height: 60)),
            ((240, 180), CGRect(x: 240, y: 140, width: 60, height: 60)),
            ((320, 140), CGRect(x: 300, y: 140, width: 60, height: 60)),
        ]
        for tool in [DrawingTool.square, .circle] {
            for (end, expected) in cases {
                let board = DrawingBoard()
                drag(tool, on: board, [(300, 200), end])
                XCTAssertEqual(DrawingGeometry.rect(screenPoints(board.elements[0])), expected, "\(tool) \(end)")
            }
        }
    }

    func testShapeWithoutSizeIsNotDrawn() {
        for tool in [DrawingTool.line, .square, .circle] {
            let board = DrawingBoard()
            drag(tool, on: board, [(300, 200)])
            drag(tool, on: board, [(300, 200), (350, 250), (300, 200)])
            XCTAssertTrue(board.isEmpty, "\(tool)")
            XCTAssertFalse(board.canUndo, "\(tool)")
        }
    }

    // MARK: - Eraser

    /// A line 4 wide along y = 100 from x = 200 to 400; the default eraser has a diameter of 20.
    private func boardWithLine() -> DrawingBoard {
        let board = DrawingBoard()
        drag(.line, on: board, [(200, 100), (400, 100)])
        return board
    }

    private func touches(_ element: DrawingElement, x: CGFloat, y: CGFloat, diameter: CGFloat = 2) -> Bool {
        let point = CGPoint(x: x, y: y)
        return element.isTouched(from: point, to: point, diameter: diameter, in: wide)
    }

    func testPartialEraserRemovesOnlyThePartUnderTheFinger() {
        let board = boardWithLine()
        drag(.eraser, on: board, [(300, 60), (300, 140)])
        XCTAssertEqual(board.elements.count, 1)
        let line = board.elements[0]
        XCTAssertFalse(touches(line, x: 300, y: 100), "nothing under the eraser")
        XCTAssertFalse(touches(line, x: 308, y: 100))
        XCTAssertTrue(touches(line, x: 315, y: 100), "the line next to it is intact")
        XCTAssertTrue(touches(line, x: 285, y: 100))
    }

    func testPartialEraserLeavesOtherAndLaterElementsAlone() {
        let board = boardWithLine()
        drag(.line, on: board, [(200, 200), (400, 200)])
        let other = board.elements[1]
        drag(.eraser, on: board, [(300, 100)])
        XCTAssertEqual(board.elements[1], other)

        drag(.line, on: board, [(250, 100), (350, 100)])
        XCTAssertTrue(board.elements[2].erasures.isEmpty)
        XCTAssertTrue(touches(board.elements[2], x: 300, y: 100), "what is drawn over the erased place is visible")
        XCTAssertFalse(touches(board.elements[0], x: 300, y: 100))
    }

    func testSeparateEraserPassesDoNotEraseBetweenThem() {
        let board = boardWithLine()
        // One movement: touched the line at 250, went down, crossed it again at 350 from below.
        // Wrongly joined traces would go through (300, 100).
        drag(.eraser, on: board, [(250, 100), (250, 160), (350, 160), (350, 40)])
        let line = board.elements[0]
        XCTAssertFalse(touches(line, x: 250, y: 100))
        XCTAssertFalse(touches(line, x: 350, y: 100))
        XCTAssertTrue(touches(line, x: 300, y: 100), "the line is intact between the touches")
    }

    func testNewPassFromTheSamePointUsesItsOwnSize() {
        let board = boardWithLine()
        drag(.eraser, on: board, [(300, 100)]) // radius 10
        board.eraserWidth = 32
        drag(.eraser, on: board, [(300, 100)]) // radius 16
        XCTAssertFalse(touches(board.elements[0], x: 313, y: 100))
        XCTAssertTrue(touches(board.elements[0], x: 320, y: 100))
    }

    func testFullyErasedElementDisappearsAndUndoBringsItBack() {
        let board = boardWithLine()
        let before = board.elements
        drag(.eraser, on: board, [(190, 100), (300, 100), (410, 100)])
        XCTAssertTrue(board.isEmpty)
        board.undo()
        XCTAssertEqual(board.elements, before, "one eraser movement is one step")
    }

    func testObjectEraserRemovesTheWholeElementWithinItsReach() {
        // Reach: eraser radius 10 + half of the width 2 = 12.
        let board = boardWithLine()
        board.eraserMode = .object
        drag(.eraser, on: board, [(300, 113)])
        XCTAssertEqual(board.elements.count, 1)
        XCTAssertTrue(board.canUndo)
        drag(.eraser, on: board, [(300, 112)])
        XCTAssertTrue(board.isEmpty)
        board.undo()
        XCTAssertEqual(board.elements.count, 1)
    }

    func testEraserSizeDoesNotDependOnTheLineWidth() {
        let board = boardWithLine()
        board.style.width = 24
        drag(.eraser, on: board, [(300, 100)])
        XCTAssertFalse(touches(board.elements[0], x: 308, y: 100))
        XCTAssertTrue(touches(board.elements[0], x: 313, y: 100), "the radius is still 10")
    }

    func testObjectEraserIgnoresErasedParts() {
        let board = boardWithLine()
        board.eraserWidth = 32
        drag(.eraser, on: board, [(300, 100)])
        board.eraserWidth = 20
        board.eraserMode = .object
        drag(.eraser, on: board, [(300, 100)])
        XCTAssertEqual(board.elements.count, 1, "a touch inside the hole removes nothing")
        drag(.eraser, on: board, [(330, 100)])
        XCTAssertTrue(board.isEmpty)
    }

    func testEraserTouchesShapeOutlinesNotTheirInside() {
        for tool in [DrawingTool.square, .circle] {
            let board = DrawingBoard()
            drag(tool, on: board, [(200, 100), (300, 200)])
            board.eraserMode = .object
            drag(.eraser, on: board, [(250, 150)])
            XCTAssertEqual(board.elements.count, 1, "\(tool): empty inside")
            drag(.eraser, on: board, [(250, 200)])
            XCTAssertTrue(board.isEmpty, "\(tool): bottom edge")
        }
    }

    func testEraserPassingByMakesNoStep() {
        let board = DrawingBoard()
        drag(.eraser, on: board, [(300, 300), (350, 300)])
        XCTAssertFalse(board.canUndo)
        drag(.line, on: board, [(200, 100), (400, 100)])
        drag(.eraser, on: board, [(300, 300), (350, 300)])
        board.undo()
        XCTAssertTrue(board.isEmpty, "the line is undone, not the empty eraser movement")
    }

    func testEraserDoesNotTouchElementsHiddenInThisLayout() {
        let board = DrawingBoard()
        drag(.line, on: board, [(10, 100), (90, 100)])
        board.tool = .eraser
        board.eraserMode = .object
        board.begin(at: CGPoint(x: 50, y: 100), in: narrow)
        board.move(to: CGPoint(x: 90, y: 30), in: narrow)
        board.end()
        XCTAssertEqual(board.elements.count, 1)
    }

    func testErasedPartStaysInPlaceInAnotherLayout() {
        let board = boardWithLine()
        drag(.eraser, on: board, [(300, 100)])
        // In the narrow layout the radar is half as large: x = 50 + (300 - 110) / 2 = 145, y = 70 + 50 = 120.
        let hole = CGPoint(x: 145, y: 120), intact = CGPoint(x: 155, y: 120)
        XCTAssertFalse(board.elements[0].isTouched(from: hole, to: hole, diameter: 2, in: narrow))
        XCTAssertTrue(board.elements[0].isTouched(from: intact, to: intact, diameter: 2, in: narrow))
    }

    func testInterruptedErasingIsKeptAsAStep() {
        let board = boardWithLine()
        let before = board.elements
        board.tool = .eraser
        board.begin(at: CGPoint(x: 300, y: 100), in: wide)
        XCTAssertFalse(board.canUndo, "no undo while erasing")
        board.interrupt()
        XCTAssertFalse(board.isStroking)
        XCTAssertNotEqual(board.elements, before)
        board.undo()
        XCTAssertEqual(board.elements, before)
    }

    func testErasingManyLongStrokesIsFastEnough() {
        let board = DrawingBoard()
        for row in 0..<40 {
            board.begin(at: CGPoint(x: 120, y: 20 + CGFloat(row) * 9), in: wide)
            for step in 1...180 {
                board.move(to: CGPoint(x: 120 + CGFloat(step) * 2, y: 20 + CGFloat(row) * 9 + CGFloat(step % 7)), in: wide)
            }
            board.end()
        }
        board.tool = .eraser
        let start = Date()
        board.begin(at: CGPoint(x: 130, y: 20), in: wide)
        for step in 1...100 {
            board.move(to: CGPoint(x: 130 + CGFloat(step) * 3, y: 20 + CGFloat(step) * 3.5), in: wide)
        }
        board.end()
        let perMove = Date().timeIntervalSince(start) / 101 * 1000
        print("DRAWING-PERF erase per move: \(perMove) ms")
        XCTAssertLessThan(perMove, 16, "an eraser movement must fit into a frame")
    }
}
