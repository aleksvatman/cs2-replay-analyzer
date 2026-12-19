import XCTest

/// UI test for a visual check: list → round → replay, with a screenshot of
/// every screen (visible in the `xcodebuild test`/Xcode report). It does not check the data
/// (`CS2AnalyzerTests` does), only that a screen opens and does not crash.
/// Simulator only: on a real device `CS2AnalyzerUITests` installs a separate
/// `-Runner.app`, which stays on the home screen as an extra icon.
final class ReplayUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOpenMirageRoundReplay() throws {
        let app = XCUIApplication()
        app.launch()
        attach(app, name: "01-match-list")

        tapRow(app, startingWith: "de_mirage")
        attach(app, name: "02-match-detail")

        // The "Rounds" section comes after the summary and the team tables: on some screens a round
        // row is below the visible area, on others it is visible at once; scroll
        // only if needed (`tapRow` decides by itself).
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        attach(app, name: "03-round-summary")

        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        attach(app, name: "04-replay")
        // The sample is parsed with the game timer and ammo (stage N7b): the timer is on the screen, the cards have ammo.
        XCTAssertTrue(app.descendants(matching: .any)["replay-timer"].waitForExistence(timeout: 3), "no game timer")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-ammo-'")).firstMatch.exists, "no ammo in the cards")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-money-'")).firstMatch.exists, "no money in the cards")

        // The play button appears only if there are both a calibration and a radar
        // image (otherwise there is a `ContentUnavailableView` without controls).
        let playButton = app.buttons["replay-play-pause"]
        if playButton.waitForExistence(timeout: 2) {
            playButton.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            attach(app, name: "05-replay-playing")
        }
    }

    /// Map and round screens: two team tables with every player on one line, and no ticks.
    func testTeamTablesOnTheMapAndRoundScreens() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_ancient")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'scoreboard-row-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        attach(app, name: "map-info")
        XCTAssertEqual(rows.count, 10)
        XCTAssertEqual(rows.element(boundBy: 0).label, "w0nderful")
        XCTAssertTrue((rows.element(boundBy: 0).value as? String ?? "").contains("kills and headshots 27 (7)"))
        XCTAssertTrue(app.staticTexts["Started as T"].exists)
        XCTAssertTrue(app.staticTexts["Started as CT"].exists)
        XCTAssertFalse(app.staticTexts["Ticks per second"].exists)

        tapRow(app, startingWith: "Round 17,", scrollableDetailPane: true)
        XCTAssertTrue(app.staticTexts["Winner"].waitForExistence(timeout: 3))
        attach(app, name: "round-info")
        XCTAssertEqual(rows.count, 10)
        XCTAssertFalse(app.staticTexts["Ticks"].exists)
        let niko = rows.matching(NSPredicate(format: "label == 'NiKo'")).firstMatch
        XCTAssertTrue((niko.value as? String ?? "").contains("clutches won 1v3"))

        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(app, name: "round-info-landscape")
    }

    /// Every screen is in English whatever the device language is: no Cyrillic label except player names.
    func testInterfaceHasNoRussianText() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        assertNoCyrillic(app, screen: "match list")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        assertNoCyrillic(app, screen: "settings")
        attach(app, name: "settings")
        app.swipeDown(velocity: .fast)

        // de_ancient: all the player names are in Latin letters.
        tapRow(app, startingWith: "de_ancient")
        assertNoCyrillic(app, screen: "map info")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        assertNoCyrillic(app, screen: "round info")
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        assertNoCyrillic(app, screen: "replay")
        app.buttons["Legend"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Timeline marks"].waitForExistence(timeout: 3))
        assertNoCyrillic(app, screen: "legend")
        attach(app, name: "legend")
    }

    private func assertNoCyrillic(_ app: XCUIApplication, screen: String, line: UInt = #line) {
        let cyrillic = "(?s).*[\\u0400-\\u04FF].*"
        XCTAssertTrue(NSPredicate(format: "SELF MATCHES %@", cyrillic).evaluate(with: "Round \u{416}"), "the search works")
        let found = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", cyrillic, cyrillic))
        let labels = found.allElementsBoundByIndex.prefix(5).map(\.label)
        // The status bar belongs to the system and is not part of the app's tree.
        XCTAssertEqual(labels, [], "Russian text on the \(screen) screen", line: line)
    }

    /// Touching a card selects the player: "Clear selection" appears and deselects everybody.
    func testTappingCardsSelectsPlayersAndClearButtonResetsThem() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let clear = app.buttons["replay-clear-selection"]
        XCTAssertFalse(clear.exists, "no button without a selection")

        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'"))
        XCTAssertGreaterThanOrEqual(cards.count, 2)
        cards.element(boundBy: 0).tap()
        XCTAssertTrue(clear.waitForExistence(timeout: 2), "a player is selected, so the button appeared")
        XCTAssertTrue(cards.element(boundBy: 0).isSelected)
        cards.element(boundBy: 1).tap()
        XCTAssertTrue(cards.element(boundBy: 1).isSelected, "the second player is added to the selection")
        XCTAssertTrue(cards.element(boundBy: 0).isSelected)

        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1), "no button after clearing")
        XCTAssertFalse(cards.element(boundBy: 0).isSelected)
        XCTAssertFalse(cards.element(boundBy: 1).isSelected)
    }

    /// Drawing (plan III): the replay does not stop, cards are not selected while drawing,
    /// the drawing stays after the tool is closed and disappears when the round screen is left.
    func testDrawingOverTheReplay() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let play = app.buttons["replay-play-pause"]
        let toggle = app.buttons["replay-draw-toggle"]
        let undo = app.buttons["drawing-undo"]
        XCTAssertFalse(undo.exists, "the palette is hidden while the tool is closed")

        play.tap()
        toggle.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        XCTAssertFalse(undo.isEnabled)
        XCTAssertEqual(play.label, "Pause", "opening the tool does not pause")

        // A stroke on the radar and a stroke started on a card.
        func drag(_ from: CGVector, _ to: CGVector) {
            app.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
        }
        drag(CGVector(dx: 0.4, dy: 0.4), CGVector(dx: 0.6, dy: 0.5))
        XCTAssertEqual(toggle.value as? String, "Elements: 1")
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'")).firstMatch
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 2", "touching a card draws a dot")
        XCTAssertFalse(app.buttons["replay-clear-selection"].exists, "and does not select the player")
        attach(app, name: "drawing-two-strokes")

        // The replay controls work while the tool is open and leave no traces.
        play.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(play.label, "Play")
        XCTAssertEqual(toggle.value as? String, "Elements: 2")

        app.buttons["drawing-clear"].tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 0")
        undo.tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 2", "clearing can be undone")
        undo.tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 1")

        app.buttons["drawing-style"].tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForExistence(timeout: 2))
        app.buttons["drawing-color-green"].tap()
        app.sliders["drawing-opacity"].adjust(toNormalizedSliderPosition: 0.4)
        app.sliders["drawing-width"].adjust(toNormalizedSliderPosition: 0.9)
        attach(app, name: "drawing-style")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForNonExistence(timeout: 2))
        drag(CGVector(dx: 0.6, dy: 0.35), CGVector(dx: 0.4, dy: 0.55))
        attach(app, name: "drawing-styled-stroke")
        let drawn = toggle.value as? String
        XCTAssertEqual(drawn, "Elements: 2")

        toggle.tap()
        XCTAssertFalse(undo.waitForExistence(timeout: 1))
        XCTAssertEqual(toggle.value as? String, drawn, "the drawing stays after the tool is closed")
        card.tap()
        XCTAssertTrue(app.buttons["replay-clear-selection"].waitForExistence(timeout: 2), "the cards can be selected again")
        XCTAssertEqual(toggle.value as? String, drawn)
        attach(app, name: "drawing-closed")

        app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Round")).firstMatch.tap()
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        XCTAssertEqual(toggle.value as? String, "Elements: 0", "no drawing after the screen is left")
    }

    /// A stroke from the left edge of the cards must not leave the round screen or open the
    /// match list (the system edge gestures start further left, in the margin).
    func testDrawingFromTheLeftEdgeOfTheCardsStaysOnTheReplay() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let toggle = app.buttons["replay-draw-toggle"]
        toggle.tap()
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'")).firstMatch
        let edge = card.coordinate(withNormalizedOffset: .zero)
        edge.withOffset(CGVector(dx: 1, dy: 40))
            .press(forDuration: 0.02, thenDragTo: edge.withOffset(CGVector(dx: 500, dy: 40)), withVelocity: .fast, thenHoldForDuration: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertTrue(app.buttons["replay-play-pause"].exists)
        XCTAssertFalse(matchListIsVisible(app))
        XCTAssertEqual(toggle.value as? String, "Elements: 1")
    }

    /// A stroke from the very edge of the screen: the "back" and list gestures are off while the drawing is open;
    /// after the tool is closed, "back" from the edge works again.
    func testEdgeSwipeIsBlockedOnlyWhileDrawing() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let toggle = app.buttons["replay-draw-toggle"]
        let play = app.buttons["replay-play-pause"]
        func swipeFromEdge(_ x: Double) {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
                .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }

        toggle.tap()
        for x in [0.0, 0.005, 0.01] {
            swipeFromEdge(x)
            XCTAssertTrue(play.exists, "a stroke from x=\(x) left the round screen")
            XCTAssertFalse(matchListIsVisible(app), "a stroke from x=\(x) opened the match list")
        }

        toggle.tap()
        swipeFromEdge(0)
        XCTAssertTrue(play.waitForNonExistence(timeout: 3), "the \"back\" gesture works again after drawing")
    }

    /// A drawing on the map survives rotation; the screenshots are for a visual check (place on the map, legend).
    func testDrawingSurvivesRotationAndTheLegend() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let toggle = app.buttons["replay-draw-toggle"]
        toggle.tap()
        func drag(_ from: CGVector, _ to: CGVector) {
            app.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
        }
        drag(CGVector(dx: 0.4, dy: 0.4), CGVector(dx: 0.6, dy: 0.5))
        drag(CGVector(dx: 0.3, dy: 0.1), CGVector(dx: 0.5, dy: 0.12))
        attach(app, name: "drawing-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertEqual(toggle.value as? String, "Elements: 2")
        XCTAssertTrue(app.buttons["ToggleSidebar"].exists, "the match list button is in place")
        attach(app, name: "drawing-landscape")
        app.buttons["replay-legend-toggle"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(app, name: "drawing-landscape-legend")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Shapes and both eraser modes (plan III, D2); the screenshots are for a visual check.
    func testDrawingShapesAndErasing() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["replay-clear-selection"].waitForExistence(timeout: 2))
        let matchListButton = app.buttons["ToggleSidebar"]
        XCTAssertTrue(matchListButton.exists, "the match list button is visible before drawing")
        let toggle = app.buttons["replay-draw-toggle"]
        toggle.tap()
        func drag(_ from: CGVector, _ to: CGVector) {
            app.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
        }
        func use(_ tool: String) {
            app.buttons["drawing-tool-\(tool)"].tap()
            XCTAssertTrue(app.buttons["drawing-tool-\(tool)"].isSelected)
        }
        // Drawing removes no button from the bar, even together with "Clear selection".
        for other in [matchListButton, app.buttons["replay-layers-toggle"], app.buttons["replay-legend-toggle"],
                      app.buttons["replay-clear-selection"], app.buttons["drawing-clear"]] {
            XCTAssertTrue(other.exists && other.isHittable, "the button \(other) is gone")
        }
        attach(app, name: "toolbar")
        use("line")
        drag(CGVector(dx: 0.2, dy: 0.3), CGVector(dx: 0.8, dy: 0.3))
        use("square")
        drag(CGVector(dx: 0.25, dy: 0.4), CGVector(dx: 0.45, dy: 0.5))
        use("circle")
        drag(CGVector(dx: 0.55, dy: 0.4), CGVector(dx: 0.75, dy: 0.5))
        XCTAssertEqual(toggle.value as? String, "Elements: 3")
        attach(app, name: "shapes")

        // Under the finger: a vertical pass through the line cuts a piece, the number of elements stays.
        // Touching the eraser selects it and opens its settings at once.
        let wholeObject = app.buttons["Whole object"]
        func closePopover() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
            XCTAssertTrue(wholeObject.waitForNonExistence(timeout: 2))
        }
        app.buttons["drawing-tool-eraser"].tap()
        XCTAssertTrue(wholeObject.waitForExistence(timeout: 2), "the settings opened at the eraser")
        XCTAssertTrue(app.sliders["drawing-eraser-width"].exists)
        XCTAssertFalse(app.buttons["drawing-color-green"].exists)
        closePopover()
        XCTAssertTrue(app.buttons["drawing-tool-eraser"].isSelected)
        XCTAssertEqual(toggle.value as? String, "Elements: 3", "closing the settings erases nothing")
        drag(CGVector(dx: 0.5, dy: 0.27), CGVector(dx: 0.5, dy: 0.33))
        XCTAssertEqual(toggle.value as? String, "Elements: 3")
        attach(app, name: "erased-partially")

        // Whole object: touching the left side of the square removes it.
        // Touching the already selected eraser opens the settings again.
        app.buttons["drawing-tool-eraser"].tap()
        XCTAssertTrue(wholeObject.waitForExistence(timeout: 2))
        wholeObject.tap()
        attach(app, name: "eraser-settings")
        closePopover()
        // The line style no longer has eraser settings, even when the eraser is selected.
        app.buttons["drawing-style"].tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForExistence(timeout: 2))
        XCTAssertFalse(wholeObject.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForNonExistence(timeout: 2))
        drag(CGVector(dx: 0.22, dy: 0.44), CGVector(dx: 0.28, dy: 0.44))
        XCTAssertEqual(toggle.value as? String, "Elements: 2")
        attach(app, name: "erased-object")
        app.buttons["drawing-undo"].tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 3", "erasing can be undone")
    }

    /// The radar is left during playback: the replay stops and resets, and when opened
    /// again it is paused at the start of the round.
    func testLeavingTheReplayWhilePlayingStopsAndResetsIt() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        let play = app.buttons["replay-play-pause"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        play.tap()
        XCTAssertEqual(play.label, "Pause", "the playback started")
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))

        // Back to the round summary (the "back" button in the navigation bar leads to "Round 1").
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Round")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()
        XCTAssertFalse(app.buttons["replay-play-pause"].waitForExistence(timeout: 2), "the radar screen is closed")

        tapRow(app, startingWith: "Replay")
        let again = app.buttons["replay-play-pause"]
        XCTAssertTrue(again.waitForExistence(timeout: 8))
        XCTAssertEqual(again.label, "Play", "the replay did not go on playing")
        let value = app.sliders.firstMatch.normalizedSliderPosition
        XCTAssertLessThan(value, 0.02, "the replay starts from the beginning of the round")
    }

    /// Rotation must not open the match list over the replay by itself (in landscape the
    /// side column used to appear with `.all`). Simulator only, like all of `CS2AnalyzerUITests`.
    func testRotatingTheScreenDoesNotReopenTheMatchList() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 3,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 8), "the replay did not open")
        XCTAssertFalse(matchListIsVisible(app), "the list is not shown in portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))
        XCTAssertTrue(app.sliders.firstMatch.exists, "the replay stayed open after the rotation")
        XCTAssertFalse(matchListIsVisible(app), "rotating to landscape must not open the match list")

        XCUIDevice.shared.orientation = .portrait
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))
        XCTAssertTrue(app.sliders.firstMatch.exists)
        XCTAssertFalse(matchListIsVisible(app), "going back to portrait does not open the list either")
    }

    /// The match list row is visible on the screen (the summary of the selected match starts the same way, so
    /// exactly the list row is looked for: the button with the score "de_mirage …" in the side column).
    private func matchListIsVisible(_ app: XCUIApplication) -> Bool {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", "de_mirage")
        let candidates = app.buttons.matching(predicate).allElementsBoundByIndex
            + app.staticTexts.matching(predicate).allElementsBoundByIndex
        return candidates.contains { $0.exists && $0.isHittable }
    }

    func testOpenAncientRoundReplay() throws {
        let app = XCUIApplication()
        app.launch()

        tapRow(app, startingWith: "de_ancient")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        attach(app, name: "ancient-radar")
    }

    /// Either the radar image itself or an explicit warning that it is missing; it must not
    /// crash in either case (see `Resources/Maps/README.md`).
    private func waitForRadarScreen(_ app: XCUIApplication) {
        // There is no "Replay: round N" title any more; the replay screen is recognized by the play button.
        let playButton = app.buttons["replay-play-pause"]
        let missingImageWarning = app.staticTexts["No radar image"]
        let missingCalibrationWarning = app.staticTexts["No radar calibration"]
        XCTAssertTrue(
            playButton.waitForExistence(timeout: 5)
            || missingImageWarning.waitForExistence(timeout: 1)
            || missingCalibrationWarning.waitForExistence(timeout: 1)
        )
    }

    /// A list/round row is a `Button` (`NavigationLink`) whose label
    /// joins all the child texts ("Round 1, T, All CT eliminated"); an exact
    /// match does not work, so the search is by the start of the label. A SwiftUI `List` sometimes
    /// keeps an extra (invisible) copy of a row in the accessibility tree, so take the first
    /// element that really `isHittable`, and scroll further if needed
    /// (`scrollableDetailPane`) with a gesture on the screen: it does not depend on the iPad
    /// size, unlike a swipe from fixed window coordinates.
    @discardableResult
    private func tapRow(
        _ app: XCUIApplication, startingWith prefix: String,
        scrollableDetailPane: Bool = false, timeout: TimeInterval = 8
    ) -> Bool {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", prefix)
        let deadline = Date().addingTimeInterval(timeout)

        repeat {
            if let button = firstHittable(app.buttons.matching(predicate)) {
                button.tap()
                return true
            }
            if let text = firstHittable(app.staticTexts.matching(predicate)) {
                text.tap()
                return true
            }
            if scrollableDetailPane {
                // Swipe with `.swipeUp()` of a particular element (not a manual
                // `press(forDuration:thenDragTo:)` by coordinates, which did not scroll the
                // `List` to the end, probably missing its gesture recognizer). The first
                // cell is taken anew on every attempt: there is always one, unlike
                // a particular label, which leaves the screen after scrolling.
                // `app.cells` sees the cells of both the sidebar and the detail column;
                // the detail column is noticeably wider (the open sidebar of an iPad is narrower),
                // which tells one from the other without relying on a particular layout.
                let cells = app.cells
                var detailCell: XCUIElement?
                for i in 0..<cells.count {
                    let cell = cells.element(boundBy: i)
                    if cell.exists, cell.frame.width > 500 {
                        detailCell = cell
                        break
                    }
                }
                detailCell?.swipeUp()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline

        XCTFail("Found no tappable element starting with \"\(prefix)\"")
        return false
    }

    private func firstHittable(_ query: XCUIElementQuery) -> XCUIElement? {
        for i in 0..<query.count {
            let element = query.element(boundBy: i)
            if element.exists, element.isHittable {
                return element
            }
        }
        return nil
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
