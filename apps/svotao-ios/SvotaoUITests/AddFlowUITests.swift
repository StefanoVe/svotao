import XCTest

final class AddFlowUITests: XCTestCase {
    private func addFoodButton(in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons["diary.addFood"]
        if identified.waitForExistence(timeout: 2) {
            return identified
        }
        return app.buttons["Aggiungi"]
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func searchField(in app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        return field
    }

    private func closeSearch(in app: XCUIApplication) {
        let close = app.buttons["chiudi"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(waitUntilKeyboardGone(app))
    }

    private func dismissAddSheet(in app: XCUIApplication) {
        for label in ["chiudi", "Chiudi"] where app.buttons[label].exists {
            app.buttons[label].tap()
            break
        }
        XCTAssertTrue(waitUntilGone(element(app, "addFood.meal")), "the add sheet did not close")
    }

    private func waitUntilKeyboardGone(_ app: XCUIApplication) -> Bool {
        waitUntilGone(app.keyboards.firstMatch)
    }

    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: 5) == .completed
    }

    private func waitUntilHittable(_ element: XCUIElement) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        return XCTWaiter().wait(for: [hittable], timeout: 5) == .completed
    }

    func testAddAndLogSavedFood() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-uiTestCameraImage", "plate-sample"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Diario"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Progressi"].exists)
        XCTAssertTrue(app.tabBars.buttons["Impostazioni"].exists)
        let addButton = addFoodButton(in: app)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))

        addButton.tap()
        XCTAssertTrue(element(app, "addFood.meal").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "addFood.message").waitForExistence(timeout: 2), "Claude mode must be hidden while the assistant is off")
        XCTAssertTrue(element(app, "addFood.camera").waitForExistence(timeout: 5))
        XCTAssertTrue(searchField(in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        let calls = element(app, "assistant.calls")
        XCTAssertTrue(calls.waitForExistence(timeout: 5))
        XCTAssertEqual(calls.label, "0", "the assistant must make no bridge calls while off")
        closeSearch(in: app)

        let meal = app.buttons["addFood.meal"]
        let camera = app.buttons["addFood.camera"]
        XCTAssertTrue(meal.waitForExistence(timeout: 5))
        XCTAssertTrue(camera.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(meal))
        XCTAssertTrue(waitUntilHittable(camera))
        camera.tap()
        element(app, "camera.shutter").tap()
        let notice = element(app, "camera.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertTrue(notice.label.contains("Non riconosciuto: inquadra il codice a barre o la tabella"), notice.label)
        XCTAssertTrue(element(app, "camera.notice.manual").exists)
        XCTAssertEqual(calls.label, "0", "a plate photo with the assistant off must make no bridge calls")
        element(app, "camera.close").tap()
        dismissAddSheet(in: app)

        addFoodButton(in: app).tap()
        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("yog")

        let result = app.staticTexts["Yogurt greco 0%"]
        XCTAssertTrue(result.waitForExistence(timeout: 2), "partial search does not show the saved food")
        result.tap()

        let register = app.buttons["Registra"]
        XCTAssertTrue(register.waitForExistence(timeout: 5))
        register.tap()
        XCTAssertTrue(app.staticTexts["Yogurt greco 0%"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.searchFields.firstMatch.exists)

        let lunchAdd = app.buttons["diary.addMeal.lunch"]
        XCTAssertTrue(lunchAdd.waitForExistence(timeout: 5))
        lunchAdd.tap()
        XCTAssertTrue(meal.waitForExistence(timeout: 5))
        XCTAssertTrue(meal.label.contains("Pranzo"), "label: \(meal.label)")
    }
}
