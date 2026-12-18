import XCTest

final class AddFlowUITests: XCTestCase {
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        return app
    }

    private func searchField(in app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        return field
    }

    func testTabBarHasThreeTabs() {
        let app = launchApp()
        XCTAssertTrue(app.tabBars.buttons["Diario"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Progressi"].exists)
        XCTAssertTrue(app.tabBars.buttons["Impostazioni"].exists)
        XCTAssertTrue(app.buttons["diary.addFood"].waitForExistence(timeout: 5))
    }

    func testToolbarAddOpensSearchWithFocusAndActions() {
        let app = launchApp()
        let addButton = app.buttons["diary.addFood"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))

        XCTAssertTrue(app.buttons["Scansiona codice a barre"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Scansiona etichetta"].exists)
    }

    func testTypingPartialNameShowsSavedFood() {
        let app = launchApp()
        let addButton = app.buttons["diary.addFood"]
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
        let addButton = app.buttons["diary.addFood"]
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
