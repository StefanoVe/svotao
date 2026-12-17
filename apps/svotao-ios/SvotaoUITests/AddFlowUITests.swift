import XCTest

final class AddFlowUITests: XCTestCase {
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        return app
    }

    /// The search is collapsed to a bottom-bar icon ("Cerca") until tapped, so open it first when its field is missing.
    private func searchField(in app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        return field
    }

    func testTabBarHasThreeTabs() {
        let app = launchApp()
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        XCTAssertEqual(tabBar.buttons.count, 3)
        XCTAssertTrue(tabBar.buttons["Diario"].exists)
        XCTAssertTrue(tabBar.buttons["Progressi"].exists)
        XCTAssertTrue(tabBar.buttons["Impostazioni"].exists)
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
        XCTAssertTrue(app.buttons["Descrivi il pasto"].exists)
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

    /// T034: search, pick the saved food, log it. Two taps after the sheet opens: the result and "Registra".
    func testSavedFoodIsLoggedFromAddSheetInTwoTaps() {
        let app = launchApp()
        let addButton = app.buttons["diary.addFood"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let search = searchField(in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("yog")

        // Tap 1: the seeded result opens the logging screen.
        let result = app.staticTexts["Yogurt greco 0%"]
        XCTAssertTrue(result.waitForExistence(timeout: 2))
        result.tap()

        // Tap 2: register. The sheet closes and the diary shows the food.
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
