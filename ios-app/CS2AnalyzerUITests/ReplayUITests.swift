import XCTest

/// UI-тест для визуальной проверки: список → раунд → повтор, со скриншотом
/// каждого экрана (виден в отчёте `xcodebuild test`/Xcode). Это не проверка данных
/// (то делает `CS2AnalyzerTests`) — только что экран открывается и не падает.
/// Только на симуляторе: `CS2AnalyzerUITests` на реальном устройстве ставит отдельный
/// `-Runner.app`, который остаётся лишней иконкой на рабочем столе.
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

        // Раздел "Раунды" идёт после сводки и списка игроков — на части экранов строка
        // раунда оказывается ниже видимой области, на других видна сразу; прокручиваем
        // только если понадобится (`tapRow` сам решает).
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        attach(app, name: "03-round-summary")

        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        attach(app, name: "04-replay")
        // Образец разобран с игровым таймером и патронами (этап N7b): таймер на экране, у карточек патроны.
        XCTAssertTrue(app.descendants(matching: .any)["replay-timer"].waitForExistence(timeout: 3), "нет игрового таймера")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-ammo-'")).firstMatch.exists, "нет патронов на карточках")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-money-'")).firstMatch.exists, "нет денег на карточках")

        // Кнопка воспроизведения появляется только если есть и калибровка, и картинка
        // радара (иначе показан `ContentUnavailableView` без элементов управления).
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
        let found = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES '(?s).*[А-Яа-яЁё].*' OR value MATCHES '(?s).*[А-Яа-яЁё].*'"))
        let labels = found.allElementsBoundByIndex.prefix(5).map(\.label)
        // The status bar belongs to the system and is not part of the app's tree.
        XCTAssertEqual(labels, [], "Russian text on the \(screen) screen", line: line)
    }

    /// Касание карточки выбирает игрока: появляется «Отменить выделение», он снимает выбор со всех.
    func testTappingCardsSelectsPlayersAndClearButtonResetsThem() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        let clear = app.buttons["replay-clear-selection"]
        XCTAssertFalse(clear.exists, "без выбора кнопки нет")

        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'"))
        XCTAssertGreaterThanOrEqual(cards.count, 2)
        cards.element(boundBy: 0).tap()
        XCTAssertTrue(clear.waitForExistence(timeout: 2), "выбран игрок — кнопка появилась")
        XCTAssertTrue(cards.element(boundBy: 0).isSelected)
        cards.element(boundBy: 1).tap()
        XCTAssertTrue(cards.element(boundBy: 1).isSelected, "второй игрок добавился к выбору")
        XCTAssertTrue(cards.element(boundBy: 0).isSelected)

        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1), "после сброса кнопки нет")
        XCTAssertFalse(cards.element(boundBy: 0).isSelected)
        XCTAssertFalse(cards.element(boundBy: 1).isSelected)
    }

    /// Рисование (план III): повтор не останавливается, карточки в режиме рисования не выбираются,
    /// рисунок остаётся после закрытия инструмента и исчезает при уходе с экрана раунда.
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
        XCTAssertFalse(undo.exists, "палитра скрыта, пока инструмент закрыт")

        play.tap()
        toggle.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        XCTAssertFalse(undo.isEnabled)
        XCTAssertEqual(play.label, "Pause", "открытие инструмента не ставит на паузу")

        // Штрих по радару и штрих, начатый на карточке.
        func drag(_ from: CGVector, _ to: CGVector) {
            app.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
        }
        drag(CGVector(dx: 0.4, dy: 0.4), CGVector(dx: 0.6, dy: 0.5))
        XCTAssertEqual(toggle.value as? String, "Elements: 1")
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'player-row-'")).firstMatch
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 2", "касание карточки рисует точку")
        XCTAssertFalse(app.buttons["replay-clear-selection"].exists, "и не выбирает игрока")
        attach(app, name: "drawing-two-strokes")

        // Управление повтором работает при открытом инструменте и не оставляет следов.
        play.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(play.label, "Play")
        XCTAssertEqual(toggle.value as? String, "Elements: 2")

        app.buttons["drawing-clear"].tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 0")
        undo.tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 2", "очистка отменяется")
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
        XCTAssertEqual(toggle.value as? String, drawn, "рисунок остаётся после закрытия инструмента")
        card.tap()
        XCTAssertTrue(app.buttons["replay-clear-selection"].waitForExistence(timeout: 2), "карточки снова выбираются")
        XCTAssertEqual(toggle.value as? String, drawn)
        attach(app, name: "drawing-closed")

        app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Round")).firstMatch.tap()
        tapRow(app, startingWith: "Replay")
        waitForRadarScreen(app)
        XCTAssertEqual(toggle.value as? String, "Elements: 0", "после ухода с экрана рисунка нет")
    }

    /// Штрих от левой границы карточек не должен уводить с экрана раунда или открывать список
    /// матчей (системные жесты от края экрана начинаются левее, в поле отступа).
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

    /// Штрих от самого края экрана: пока открыто рисование, жесты «назад» и выезда списка отключены;
    /// после закрытия инструмента «назад» от края снова работает.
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
            XCTAssertTrue(play.exists, "штрих от x=\(x) увёл с экрана раунда")
            XCTAssertFalse(matchListIsVisible(app), "штрих от x=\(x) открыл список матчей")
        }

        toggle.tap()
        swipeFromEdge(0)
        XCTAssertTrue(play.waitForNonExistence(timeout: 3), "после рисования жест «назад» снова работает")
    }

    /// Рисунок на карте переживает поворот; снимки для проверки глазами (место на карте, легенда).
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
        XCTAssertTrue(app.buttons["ToggleSidebar"].exists, "кнопка списка матчей на месте")
        attach(app, name: "drawing-landscape")
        app.buttons["replay-legend-toggle"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(app, name: "drawing-landscape-legend")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Фигуры и оба режима ластика (план III, D2); снимки — для проверки глазами.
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
        XCTAssertTrue(matchListButton.exists, "кнопка списка матчей видна до рисования")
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
        // Рисование не убирает ни одной кнопки панели, даже вместе с «Отменить выделение».
        for other in [matchListButton, app.buttons["replay-layers-toggle"], app.buttons["replay-legend-toggle"],
                      app.buttons["replay-clear-selection"], app.buttons["drawing-clear"]] {
            XCTAssertTrue(other.exists && other.isHittable, "пропала кнопка \(other)")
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

        // Под пальцем: вертикальный проход через линию вырезает кусок, элементов столько же.
        // Касание ластика выбирает его и сразу открывает его настройки.
        let wholeObject = app.buttons["Whole object"]
        func closePopover() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
            XCTAssertTrue(wholeObject.waitForNonExistence(timeout: 2))
        }
        app.buttons["drawing-tool-eraser"].tap()
        XCTAssertTrue(wholeObject.waitForExistence(timeout: 2), "настройки открылись у ластика")
        XCTAssertTrue(app.sliders["drawing-eraser-width"].exists)
        XCTAssertFalse(app.buttons["drawing-color-green"].exists)
        closePopover()
        XCTAssertTrue(app.buttons["drawing-tool-eraser"].isSelected)
        XCTAssertEqual(toggle.value as? String, "Elements: 3", "закрытие настроек ничего не стирает")
        drag(CGVector(dx: 0.5, dy: 0.27), CGVector(dx: 0.5, dy: 0.33))
        XCTAssertEqual(toggle.value as? String, "Elements: 3")
        attach(app, name: "erased-partially")

        // Объект целиком: касание левой стороны квадрата убирает его.
        // Повторное касание уже выбранного ластика снова открывает настройки.
        app.buttons["drawing-tool-eraser"].tap()
        XCTAssertTrue(wholeObject.waitForExistence(timeout: 2))
        wholeObject.tap()
        attach(app, name: "eraser-settings")
        closePopover()
        // В стиле линии настроек ластика больше нет, даже когда ластик выбран.
        app.buttons["drawing-style"].tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForExistence(timeout: 2))
        XCTAssertFalse(wholeObject.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        XCTAssertTrue(app.buttons["drawing-color-green"].waitForNonExistence(timeout: 2))
        drag(CGVector(dx: 0.22, dy: 0.44), CGVector(dx: 0.28, dy: 0.44))
        XCTAssertEqual(toggle.value as? String, "Elements: 2")
        attach(app, name: "erased-object")
        app.buttons["drawing-undo"].tap()
        XCTAssertEqual(toggle.value as? String, "Elements: 3", "стирание отменяется")
    }

    /// Ушли с радара во время воспроизведения: повтор останавливается и сбрасывается, при новом
    /// открытии он стоит на паузе с начала раунда.
    func testLeavingTheReplayWhilePlayingStopsAndResetsIt() throws {
        let app = XCUIApplication()
        app.launch()
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 1,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        let play = app.buttons["replay-play-pause"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        play.tap()
        XCTAssertEqual(play.label, "Pause", "воспроизведение пошло")
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))

        // Назад к сводке раунда (кнопка «назад» в панели навигации ведёт на «Раунд 1»).
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Round")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()
        XCTAssertFalse(app.buttons["replay-play-pause"].waitForExistence(timeout: 2), "экран радара закрыт")

        tapRow(app, startingWith: "Replay")
        let again = app.buttons["replay-play-pause"]
        XCTAssertTrue(again.waitForExistence(timeout: 8))
        XCTAssertEqual(again.label, "Play", "повтор не продолжил играть")
        let value = app.sliders.firstMatch.normalizedSliderPosition
        XCTAssertLessThan(value, 0.02, "повтор начался с начала раунда")
    }

    /// Поворот экрана не должен сам открывать список матчей поверх повтора (раньше в ландшафте
    /// боковая колонка `.all` появлялась сама). Только на симуляторе, как и весь `CS2AnalyzerUITests`.
    func testRotatingTheScreenDoesNotReopenTheMatchList() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        tapRow(app, startingWith: "de_mirage")
        tapRow(app, startingWith: "Round 3,", scrollableDetailPane: true)
        tapRow(app, startingWith: "Replay")
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 8), "повтор не открылся")
        XCTAssertFalse(matchListIsVisible(app), "в портрете список не показан")

        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))
        XCTAssertTrue(app.sliders.firstMatch.exists, "повтор остался открыт после поворота")
        XCTAssertFalse(matchListIsVisible(app), "поворот в ландшафт не должен открывать список матчей")

        XCUIDevice.shared.orientation = .portrait
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))
        XCTAssertTrue(app.sliders.firstMatch.exists)
        XCTAssertFalse(matchListIsVisible(app), "возврат в портрет тоже не открывает список")
    }

    /// Строка списка матчей видна на экране (сводка выбранного матча начинается так же, поэтому
    /// ищем именно строку списка: кнопку со счётом «de_mirage …» в боковой колонке).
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

    /// Либо сама картинка радара, либо явное предупреждение об её отсутствии — падать
    /// в любом случае не должно (см. `Resources/Maps/README.md`).
    private func waitForRadarScreen(_ app: XCUIApplication) {
        // Заголовка «Повтор — раунд N» больше нет; экран повтора узнаём по кнопке воспроизведения.
        let playButton = app.buttons["replay-play-pause"]
        let missingImageWarning = app.staticTexts["No radar image"]
        let missingCalibrationWarning = app.staticTexts["No radar calibration"]
        XCTAssertTrue(
            playButton.waitForExistence(timeout: 5)
            || missingImageWarning.waitForExistence(timeout: 1)
            || missingCalibrationWarning.waitForExistence(timeout: 1)
        )
    }

    /// Строка списка/раунда — это `Button` (`NavigationLink`) с меткой, которая
    /// объединяет все дочерние тексты ("Раунд 1, T, Уничтожены все CT"); точное
    /// совпадение не подходит, поэтому ищем по началу строки. `List` в SwiftUI иногда
    /// держит в дереве доступности лишнюю (невидимую) копию строки — берём первый
    /// элемент, который действительно `isHittable`, и при необходимости докручиваем
    /// (`scrollableDetailPane`) жестом по экрану — он не завязан на конкретный размер
    /// iPad, в отличие от свайпа от фиксированных координат окна.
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
                // Свайп через `.swipeUp()` конкретного элемента (не ручной
                // `press(forDuration:thenDragTo:)` по координатам — тот не долистывал
                // `List`, похоже, не попадая в его жестовый распознаватель). Берём первую
                // ячейку заново на каждой попытке — она всегда есть, в отличие от
                // конкретной подписи, которая после прокрутки уйдёт с экрана.
                // `app.cells` видит ячейки и сайдбара, и detail-колонки вперемешку;
                // detail-колонка заметно шире (сайдбар у iPad в раскрытом виде уже),
                // так отличаем одну от другой без привязки к конкретному макету.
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

        XCTFail("Не нашёл кликабельный элемент, начинающийся с «\(prefix)»")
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
