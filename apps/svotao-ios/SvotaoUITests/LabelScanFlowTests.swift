import XCTest

/// Label scan end to end, with a bundled image instead of the camera (T030).
/// The app reads `label-sample.png` from its own bundle when launched with `-uiTestLabelImage`.
final class LabelScanFlowTests: XCTestCase {
    private let foodName = "Etichetta di prova"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testScanLabelSavesAndLogsFood() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uiTesting", "-uiTestLabelImage", "label-sample"]
        app.launch()

        // Diary toolbar "+" → Scansiona etichetta (the bundled image is read without a tap).
        let addButton = app.buttons["diary.addFood"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()
        let scanEntry = app.buttons["Scansiona etichetta"]
        XCTAssertTrue(scanEntry.waitForExistence(timeout: 10))
        scanEntry.tap()

        // Review: the values were read, so the name is the only thing to type.
        let nameField = app.textFields["labelReview.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 30), "La revisione dell'etichetta non si apre")
        nameField.tap()
        nameField.typeText(foodName)

        let save = app.buttons["labelReview.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()

        // Quantity and meal, then log.
        let logButton = app.buttons["Registra"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 10), "La schermata di registrazione non si apre")
        logButton.tap()

        // Back in the diary, the food is listed.
        XCTAssertTrue(app.staticTexts[foodName].waitForExistence(timeout: 10),
                      "L'alimento non compare nel diario")
    }
}
