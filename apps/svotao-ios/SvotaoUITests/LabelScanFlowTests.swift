import XCTest

final class LabelScanFlowTests: XCTestCase {
    private let foodName = "Etichetta di prova"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func addFoodButton(in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons["diary.addFood"]
        if identified.waitForExistence(timeout: 2) {
            return identified
        }
        return app.buttons["Aggiungi"]
    }

    func testScanLabelSavesAndLogsFood() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uiTesting", "-uiTestLabelImage", "label-sample"]
        app.launch()

        let addButton = addFoodButton(in: app)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()
        let scanEntry = app.buttons["addFood.camera"]
        XCTAssertTrue(scanEntry.waitForExistence(timeout: 10))
        scanEntry.tap()

        let shutter = app.descendants(matching: .any).matching(identifier: "camera.shutter").firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        shutter.tap()

        let nameField = app.textFields["labelReview.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 30), "La revisione dell'etichetta non si apre")
        nameField.tap()
        nameField.typeText(foodName)

        let save = app.buttons["labelReview.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()

        let logButton = app.buttons["Registra"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 10), "La schermata di registrazione non si apre")
        logButton.tap()

        XCTAssertTrue(app.staticTexts[foodName].waitForExistence(timeout: 10),
                      "L'alimento non compare nel diario")
    }
}
