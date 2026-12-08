import XCTest

final class ButtonTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    func testHomeOpensEachMode() {
        tap("home.focus", label: "Focus")
        XCTAssertTrue(app.buttons["focus.Weather"].waitForExistence(timeout: 3))
        app.buttons["focus.Weather"].tap()
        XCTAssertTrue(app.staticTexts["Weather"].waitForExistence(timeout: 3))

        tap("home.progress", label: "Progress")
        XCTAssertTrue(app.buttons["progress.placement"].waitForExistence(timeout: 3) || app.staticTexts["Vocab"].exists)
        goBack(to: "Hablo")

        tap("home.tutor", label: "Tutor")
        XCTAssertTrue(app.buttons["placement.start"].waitForExistence(timeout: 4) || app.buttons["tutor.start"].exists)
        goBack(to: "Hablo")

        tap("home.listen", label: "Listen")
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 4))
        goBack(to: "Hablo")

        tap("home.drive", label: "Drive")
        XCTAssertTrue(app.buttons["drive.start"].waitForExistence(timeout: 4))
        goBack(to: "Hablo")

        tap("home.cards", label: "Cards")
        XCTAssertTrue(app.buttons["cards.patterns"].waitForExistence(timeout: 4))
        goBack(to: "Hablo")

        tap("home.chat", label: "Chat")
        XCTAssertTrue(field().waitForExistence(timeout: 4))
    }

    func testFocusChangesTheTopic() {
        tap("home.focus", label: "Focus")
        app.buttons["focus.Restaurants"].tap()
        XCTAssertTrue(app.staticTexts["Restaurants"].waitForExistence(timeout: 3))
    }

    func testSettingsSaveShowsAResult() {
        tap("home.settings", label: "Settings")
        let save = app.buttons["settings.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        save.tap()
        XCTAssertTrue(app.staticTexts["Offline"].waitForExistence(timeout: 4))
    }

    func testPlacementSkipThenTutorStart() {
        tap("home.tutor", label: "Tutor")
        let skip = app.buttons["placement.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 4))
        skip.tap()
        let start = app.buttons["tutor.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        start.tap()
        dismissPrompts()
        assertVisible(["Speaking", "Your turn", "Type it", "One moment"])
    }

    func testPlacementAnswerAdvances() {
        tap("home.tutor", label: "Tutor")
        XCTAssertTrue(app.buttons["placement.start"].waitForExistence(timeout: 4))
        app.buttons["placement.start"].tap()
        let choice = app.buttons["placement.choice.0"]
        XCTAssertTrue(choice.waitForExistence(timeout: 3))
        choice.tap()
        XCTAssertTrue(app.staticTexts["Listen."].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["placement.play"].exists)
    }

    func testCardsStartShowsTheFirstCard() {
        tap("home.cards", label: "Cards")
        tap("cards.patterns", label: "Patterns")
        let start = app.buttons["cards.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        start.tap()
        assertVisibleButtonOrText(["cards.go", "Go"], texts: ["How do you say this in Spanish?", "¿En español?"])
    }

    func testListenStartShowsPlayback() {
        tap("home.listen", label: "Listen")
        tap("listen.start", label: "Start")
        assertVisible(["Playing", "Paused", "Pause", "Resume"])
    }

    func testDriveStartResponds() {
        tap("home.drive", label: "Drive")
        tap("drive.start", label: "Start")
        dismissPrompts()
        assertVisible(["Speaking", "Listening", "One moment", "Type a reply"])
    }

    func testChatSendShowsTheLine() {
        tap("home.chat", label: "Chat")
        let draft = field()
        XCTAssertTrue(draft.waitForExistence(timeout: 4))
        draft.tap()
        draft.typeText("Hola")
        app.buttons["chat.send"].tap()
        XCTAssertTrue(app.staticTexts["Hola"].waitForExistence(timeout: 4))
        let value = draft.value as? String ?? ""
        XCTAssertNotEqual(value, "Hola")
    }

    private func tap(_ id: String, label: String) {
        let identified = app.buttons[id]
        if identified.waitForExistence(timeout: 2) {
            if !identified.isHittable { app.swipeUp() }
            identified.tap()
            return
        }
        let named = app.buttons[label]
        if !named.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(named.waitForExistence(timeout: 2), "Missing \(id) / \(label)")
        named.tap()
    }

    private func goBack(to title: String) {
        let back = app.navigationBars.buttons[title]
        if back.waitForExistence(timeout: 2) {
            back.tap()
            return
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func field() -> XCUIElement {
        let textField = app.textFields["chat.draft"]
        if textField.exists { return textField }
        return app.textViews["chat.draft"]
    }

    private func assertVisible(_ labels: [String]) {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            for label in labels where app.staticTexts[label].exists || app.buttons[label].exists {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("None of \(labels) appeared")
    }

    private func assertVisibleButtonOrText(_ buttons: [String], texts: [String]) {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            for id in buttons where app.buttons[id].exists { return }
            for text in texts where app.staticTexts[text].exists { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("Expected one of \(buttons) or \(texts)")
    }

    private func dismissPrompts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "OK", "Don’t Allow", "Don't Allow"] {
            let button = springboard.buttons[label]
            if button.waitForExistence(timeout: 1) {
                button.tap()
                return
            }
        }
        addUIInterruptionMonitor(withDescription: "permission") { alert in
            for label in ["Allow", "OK", "Don’t Allow", "Don't Allow"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app.swipeUp()
    }
}
