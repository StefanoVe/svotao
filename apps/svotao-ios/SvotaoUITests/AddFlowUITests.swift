import XCTest

final class AddFlowUITests: XCTestCase {
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        return app
    }

    private func addFoodButton(in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons["diary.addFood"]
        if identified.waitForExistence(timeout: 2) {
            return identified
        }
        return app.buttons["Aggiungi"]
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

    private func waitUntilKeyboardGone(_ app: XCUIApplication) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        return XCTWaiter().wait(for: [gone], timeout: 5) == .completed
    }

    private func waitUntilHittable(_ element: XCUIElement) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        return XCTWaiter().wait(for: [hittable], timeout: 5) == .completed
    }

    func testTabBarHasThreeTabs() {
        let app = launchApp()
        XCTAssertTrue(app.tabBars.buttons["Diario"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Progressi"].exists)
        XCTAssertTrue(app.tabBars.buttons["Impostazioni"].exists)
        XCTAssertTrue(addFoodButton(in: app).waitForExistence(timeout: 5))
    }

    func testToolbarAddOpensSearchWithFocusAndActions() {
        let app = launchApp()
        let addButton = addFoodButton(in: app)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))

        closeSearch(in: app)

        let meal = app.buttons["addFood.meal"]
        let camera = app.buttons["addFood.camera"]
        XCTAssertTrue(meal.waitForExistence(timeout: 5))
        XCTAssertTrue(camera.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(meal))
        XCTAssertTrue(waitUntilHittable(camera))
    }

    func testTypingPartialNameShowsSavedFood() {
        let app = launchApp()
        let addButton = addFoodButton(in: app)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("yog")

        let food = app.staticTexts["Yogurt greco 0%"]
        XCTAssertTrue(food.waitForExistence(timeout: 2))
    }

    func testSavedFoodIsLoggedFromAddSheetInTwoTaps() {
        let app = launchApp()
        let addButton = addFoodButton(in: app)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("yog")

        let result = app.staticTexts["Yogurt greco 0%"]
        XCTAssertTrue(result.waitForExistence(timeout: 2))
        result.tap()

        let register = app.buttons["Registra"]
        XCTAssertTrue(register.waitForExistence(timeout: 5))
        register.tap()

        XCTAssertTrue(app.staticTexts["Yogurt greco 0%"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.searchFields.firstMatch.exists)
    }

    func testPerMealAddForLunchOpensSheetTitledPranzo() {
        let app = launchApp()
        let lunchAdd = app.buttons["diary.addMeal.lunch"]
        XCTAssertTrue(lunchAdd.waitForExistence(timeout: 5))
        lunchAdd.tap()

        let meal = app.buttons["addFood.meal"]
        XCTAssertTrue(meal.waitForExistence(timeout: 5))
        XCTAssertTrue(meal.label.contains("Pranzo"), "label: \(meal.label)")
    }
}
