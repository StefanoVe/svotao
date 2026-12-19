import XCTest

final class ClaudeAssistantUITests: XCTestCase {
    private let sendKeyLabels = ["Invia", "Send"]
    private let closeLabels = ["chiudi", "Chiudi"]

    private func launch(scenario: String? = nil, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-uiTesting"]
        if let scenario {
            arguments += ["-uiTestingAssistant", scenario]
        }
        app.launchArguments = arguments + extraArguments
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func staticText(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func openAddSheet(_ app: XCUIApplication) {
        let identified = app.buttons["diary.addFood"]
        let addButton = identified.waitForExistence(timeout: 2) ? identified : app.buttons["Aggiungi"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()
        XCTAssertTrue(element(app, "addFood.meal").waitForExistence(timeout: 5))
    }

    private func searchField(in app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        return field
    }

    private func enterClaudeMode(_ app: XCUIApplication) {
        let message = element(app, "addFood.message")
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.tap()
        XCTAssertTrue(app.textFields["addFood.composer"].waitForExistence(timeout: 5))
    }

    private func sendFromComposer(_ app: XCUIApplication, text: String) {
        let composer = app.textFields["addFood.composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText(text)
        tapKeyboardSendKey(app)
    }

    private func resendFromComposer(_ app: XCUIApplication) {
        let composer = app.textFields["addFood.composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        tapKeyboardSendKey(app)
    }

    private func tapKeyboardSendKey(_ app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        for label in sendKeyLabels where keyboard.buttons[label].exists {
            keyboard.buttons[label].tap()
            return
        }
        XCTFail("the keyboard has no send key (\(sendKeyLabels.joined(separator: " / ")))")
    }

    private func closeSheet(_ app: XCUIApplication) {
        for label in closeLabels where app.buttons[label].exists {
            app.buttons[label].tap()
            return
        }
        XCTFail("the add sheet close button was not found")
    }

    private func calls(_ app: XCUIApplication) -> String {
        let label = element(app, "assistant.calls")
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        return label.label
    }

    private func diaryEntryCount(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(identifier: "diary.entry").count
    }

    private func composerText(_ app: XCUIApplication) -> String? {
        app.textFields["addFood.composer"].value as? String
    }

    private func dismissSheet(_ app: XCUIApplication) {
        closeSheet(app)
        let sheetMeal = element(app, "addFood.meal")
        if !sheetMeal.waitForNonExistence(timeout: 3) {
            closeSheet(app)
        }
        waitForDisappearance(sheetMeal)
    }

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 10) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: timeout), .completed, "\(element.identifier) is still on screen")
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), element.identifier)
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: timeout), .completed, "\(element.identifier) is not hittable")
    }

    private func isClearOfBottomBar(_ app: XCUIApplication, _ element: XCUIElement) -> Bool {
        element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 160
    }

    private func scrollUntilHittable(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier)
        var swipes = 0
        while !isClearOfBottomBar(app, element) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(isClearOfBottomBar(app, element), "\(element.identifier) is not clear of the bottom bar after \(swipes) swipes")
    }

    private func yesterdayDayIdentifier() -> String {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let parts = calendar.dateComponents([.year, .month, .day], from: yesterday)
        return String(format: "diary.day.%04ld-%02ld-%02ld", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func openYesterdayInDiary(_ app: XCUIApplication) {
        let day = element(app, yesterdayDayIdentifier())
        for _ in 0 ..< 3 where !day.exists {
            app.swipeDown()
        }
        XCTAssertTrue(day.waitForExistence(timeout: 5), yesterdayDayIdentifier())
        day.tap()
        expandDinnerCard(app)
    }

    private func expandDinnerCard(_ app: XCUIApplication) {
        expandMealCard(app, slot: "dinner")
    }

    private func expandMealCard(_ app: XCUIApplication, slot: String) {
        let card = element(app, "diary.meal.\(slot)")
        scrollUntilHittable(app, card)
        if card.value as? String != "espanso" {
            card.tap()
        }
    }

    private func diaryEntryLabels(_ app: XCUIApplication) -> String {
        app.descendants(matching: .any).matching(identifier: "diary.entry").allElementsBoundByIndex
            .map { $0.label }.joined(separator: " | ")
    }

    private func tapDiaryEntry(_ app: XCUIApplication) {
        let entry = element(app, "diary.entry")
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "diary.entry")
        scrollUntilHittable(app, entry)
        entry.tap()
    }

    func testSentenceToProposalToRecap() {
        let search = launch(scenario: "oneFood")
        openAddSheet(search)
        searchField(in: search).typeText("yog\n")
        XCTAssertEqual(calls(search), "0")
        search.terminate()

        let app = launch(scenario: "oneFood")
        openAddSheet(app)
        enterClaudeMode(app)
        let request = "una barretta di soffio alla granella di pistacchio"
        sendFromComposer(app, text: request)

        let card = element(app, "assistant.card.0")
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertTrue(card.label.contains("Soffio Fixture Pistacchio"), card.label)
        XCTAssertTrue(card.label.contains("YAZIO"), card.label)
        XCTAssertTrue(card.label.contains("161 kcal"), card.label)
        element(app, "assistant.card.0.ok").tap()

        let recap = element(app, "assistant.recap")
        XCTAssertTrue(recap.waitForExistence(timeout: 10))
        XCTAssertTrue(recap.label.contains("Soffio Fixture Pistacchio"), recap.label)
        XCTAssertTrue(recap.label.contains("161"), recap.label)
        XCTAssertTrue(staticText(app, containing: "Cena").exists)
        XCTAssertTrue(element(app, "assistant.recap.kcalLeft").waitForExistence(timeout: 5))

        element(app, "assistant.recap.undo").tap()
        XCTAssertTrue(app.textFields["addFood.composer"].waitForExistence(timeout: 5))
        XCTAssertEqual(composerText(app), request)

        resendFromComposer(app)
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        element(app, "assistant.card.0.ok").tap()
        XCTAssertTrue(recap.waitForExistence(timeout: 10))

        element(app, "assistant.recap.addMore").tap()
        XCTAssertTrue(app.textFields["addFood.composer"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(composerText(app), request)
        dismissSheet(app)
        openYesterdayInDiary(app)
        XCTAssertTrue(element(app, "diary.entry").waitForExistence(timeout: 5))
        XCTAssertEqual(diaryEntryCount(app), 1)
        app.terminate()

        let multi = launch(scenario: "twoFoods")
        openAddSheet(multi)
        enterClaudeMode(multi)
        sendFromComposer(multi, text: "una barretta e una mela")
        let multiOK = element(multi, "assistant.multi.ok")
        XCTAssertTrue(multiOK.waitForExistence(timeout: 15))
        XCTAssertFalse(element(multi, "assistant.recap").exists)
        XCTAssertEqual(diaryEntryCount(multi), 0)
        multiOK.tap()
        XCTAssertTrue(element(multi, "assistant.recap").waitForExistence(timeout: 10))
        element(multi, "assistant.recap.done").tap()
        waitForDisappearance(element(multi, "addFood.meal"))
        openYesterdayInDiary(multi)
        XCTAssertTrue(element(multi, "diary.entry").waitForExistence(timeout: 5))
        XCTAssertEqual(diaryEntryCount(multi), 2)
        multi.terminate()
    }

    func testAssistantOffAndFailures() {
        let off = launch()
        openAddSheet(off)
        XCTAssertFalse(element(off, "addFood.message").waitForExistence(timeout: 2))
        XCTAssertTrue(element(off, "addFood.camera").waitForExistence(timeout: 5))
        _ = searchField(in: off)
        XCTAssertEqual(calls(off), "0")
        off.terminate()

        let failures: [(scenario: String, note: String)] = [
            ("unauthorized", "Password del bridge non valida"),
            ("timeout", "Assistente non raggiungibile"),
            ("isError", "Assistente non riuscito"),
            ("invalidTwice", "Assistente non riuscito"),
        ]
        let request = "un panino con la mortadella"
        for failure in failures {
            let app = launch(scenario: failure.scenario)
            openAddSheet(app)
            enterClaudeMode(app)
            sendFromComposer(app, text: request)

            let note = element(app, "assistant.note")
            XCTAssertTrue(note.waitForExistence(timeout: 15), failure.scenario)
            XCTAssertTrue(staticText(app, containing: failure.note).waitForExistence(timeout: 5), failure.scenario)
            XCTAssertTrue(element(app, "assistant.retry").exists, failure.scenario)
            XCTAssertTrue(element(app, "assistant.note.manual").exists, failure.scenario)
            XCTAssertEqual(composerText(app), request, failure.scenario)

            element(app, "assistant.note.dismiss").tap()
            XCTAssertTrue(app.textFields["addFood.composer"].waitForExistence(timeout: 5), failure.scenario)
            XCTAssertEqual(composerText(app), request, failure.scenario)
            app.terminate()
        }
    }

    func testCameraRoutes() {
        let plate = launch(scenario: "plate", extraArguments: ["-uiTestCameraImage", "plate-sample"])
        openAddSheet(plate)
        XCTAssertTrue(element(plate, "addFood.meal").waitForExistence(timeout: 5))
        XCTAssertTrue(element(plate, "addFood.message").waitForExistence(timeout: 5))
        XCTAssertTrue(element(plate, "addFood.camera").waitForExistence(timeout: 5))
        element(plate, "addFood.camera").tap()
        element(plate, "camera.shutter").tap()
        let card = element(plate, "assistant.card.0")
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        element(plate, "assistant.card.0.ok").tap()
        XCTAssertTrue(element(plate, "assistant.recap").waitForExistence(timeout: 10))
        plate.terminate()

        let label = launch(extraArguments: ["-uiTestCameraImage", "label-sample"])
        openAddSheet(label)
        element(label, "addFood.camera").tap()
        element(label, "camera.shutter").tap()
        XCTAssertTrue(element(label, "labelReview.name").waitForExistence(timeout: 15))
        label.terminate()

        let plateOff = launch(extraArguments: ["-uiTestCameraImage", "plate-sample"])
        openAddSheet(plateOff)
        XCTAssertFalse(element(plateOff, "addFood.message").waitForExistence(timeout: 2))
        XCTAssertTrue(element(plateOff, "addFood.meal").waitForExistence(timeout: 5))
        element(plateOff, "addFood.camera").tap()
        element(plateOff, "camera.shutter").tap()
        let notice = element(plateOff, "camera.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertTrue(
            notice.label.contains("Non riconosciuto: inquadra il codice a barre o la tabella"), notice.label)
        XCTAssertTrue(element(plateOff, "camera.notice.manual").exists)
        XCTAssertEqual(calls(plateOff), "0")
        plateOff.terminate()

        let barcode = launch(scenario: "photoIsBarcode", extraArguments: ["-uiTestCameraImage", "plate-sample"])
        openAddSheet(barcode)
        element(barcode, "addFood.camera").tap()
        element(barcode, "camera.shutter").tap()
        XCTAssertTrue(element(barcode, "logFood.register").waitForExistence(timeout: 15))
        barcode.terminate()
    }

    func testRejectAndPickAlternative() {
        let app = launch(scenario: "alternatives")
        openAddSheet(app)
        enterClaudeMode(app)
        sendFromComposer(app, text: "soffio alla granella e una mela")

        let firstRow = element(app, "assistant.card.0")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15))
        let secondRow = element(app, "assistant.card.1")
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5))
        let secondRowBefore = secondRow.label

        element(app, "assistant.card.0.no").tap()
        let alternatives = (0 ..< 3).map { element(app, "assistant.card.0.alt.\($0)") }
        for alternative in alternatives {
            XCTAssertTrue(alternative.waitForExistence(timeout: 10))
            XCTAssertTrue(
                ["Libreria", "YAZIO", "Open Food Facts", "OFF"].contains { alternative.label.contains($0) }, alternative.label)
        }

        let searchAgain = element(app, "assistant.card.0.searchAgain")
        scrollUntilHittable(app, searchAgain)
        searchAgain.tap()
        let refine = element(app, "assistant.card.0.refine")
        scrollUntilHittable(app, refine)
        refine.tap()
        refine.typeText("lindt")
        let searchAgainGo = element(app, "assistant.card.0.searchAgain.go")
        scrollUntilHittable(app, searchAgainGo)
        searchAgainGo.tap()
        let refreshed = (0 ..< 3).map { element(app, "assistant.card.0.alt.\($0)") }
        XCTAssertTrue(refreshed[0].waitForExistence(timeout: 10))
        for alternative in refreshed {
            XCTAssertFalse(alternative.label.hasPrefix("Soffio Fixture Pistacchio,"), alternative.label)
        }

        let picked = refreshed[0].label.components(separatedBy: ",").first ?? ""
        refreshed[0].tap()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        XCTAssertTrue(firstRow.label.hasPrefix(picked), firstRow.label)
        XCTAssertEqual(secondRow.label, secondRowBefore)

        let removeSecond = element(app, "assistant.card.1.remove")
        scrollUntilHittable(app, removeSecond)
        removeSecond.tap()
        let multiOK = element(app, "assistant.multi.ok")
        scrollUntilHittable(app, multiOK)
        multiOK.tap()
        XCTAssertTrue(element(app, "assistant.recap").waitForExistence(timeout: 10))
        element(app, "assistant.recap.done").tap()
        waitForDisappearance(element(app, "addFood.meal"))
        openYesterdayInDiary(app)
        XCTAssertTrue(element(app, "diary.entry").waitForExistence(timeout: 5))
        XCTAssertEqual(diaryEntryCount(app), 1, diaryEntryLabels(app))
        app.terminate()
    }

    func testEstimateBadgeLifecycle() {
        let app = launch(scenario: "allEmpty")
        openAddSheet(app)
        enterClaudeMode(app)
        sendFromComposer(app, text: "dolce al cocco")

        XCTAssertTrue(element(app, "assistant.card.0").waitForExistence(timeout: 15))
        XCTAssertTrue(element(app, "badge.estimate").waitForExistence(timeout: 5))
        XCTAssertTrue(
            staticText(app, containing: "Non trovato su YAZIO né Open Food Facts: valori stimati").exists)
        element(app, "assistant.card.0.ok").tap()
        XCTAssertTrue(element(app, "assistant.recap").waitForExistence(timeout: 10))
        element(app, "assistant.recap.done").tap()
        waitForDisappearance(element(app, "addFood.meal"))
        waitUntilHittable(element(app, "diary.entry"))
        XCTAssertTrue(element(app, "badge.estimate").exists)

        openAddSheet(app)
        searchField(in: app).typeText("dolce\n")
        XCTAssertTrue(staticText(app, containing: "Dolce").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "badge.estimate").exists)
        dismissSheet(app)

        tapDiaryEntry(app)
        let quantity = app.textFields["Quantità"]
        XCTAssertTrue(quantity.waitForExistence(timeout: 5))
        quantity.doubleTap()
        quantity.typeText("120")
        app.buttons["Salva"].tap()
        waitForDisappearance(app.buttons["Salva"])
        XCTAssertTrue(element(app, "badge.estimate").waitForExistence(timeout: 5))
        tapDiaryEntry(app)
        let mealPicker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pasto'")).firstMatch
        XCTAssertTrue(mealPicker.waitForExistence(timeout: 5))
        mealPicker.tap()
        app.buttons["Pranzo"].tap()
        app.buttons["Salva"].tap()
        waitForDisappearance(app.buttons["Salva"])
        expandMealCard(app, slot: "lunch")
        XCTAssertTrue(element(app, "badge.estimate").waitForExistence(timeout: 5))

        tapDiaryEntry(app)
        element(app, "entryEdit.editValues").tap()
        app.buttons["Salva"].tap()
        waitForDisappearance(app.navigationBars["Modifica valori"])
        app.navigationBars["Modifica"].buttons["Salva"].tap()
        waitForDisappearance(app.navigationBars["Modifica"])
        XCTAssertFalse(element(app, "badge.estimate").waitForExistence(timeout: 2))

        openAddSheet(app)
        enterClaudeMode(app)
        sendFromComposer(app, text: "dolce al cocco")
        XCTAssertTrue(element(app, "assistant.card.0").waitForExistence(timeout: 15))
        XCTAssertTrue(element(app, "badge.estimate").waitForExistence(timeout: 5))
        element(app, "assistant.card.0.ok").tap()
        XCTAssertTrue(element(app, "assistant.recap").waitForExistence(timeout: 10))
        element(app, "assistant.recap.done").tap()
        waitForDisappearance(element(app, "addFood.meal"))
        waitUntilHittable(element(app, "diary.entry"))
        XCTAssertEqual(diaryEntryCount(app), 2)
        XCTAssertTrue(staticText(app, containing: "456").exists)
        app.terminate()

        let failed = launch(scenario: "sourceFailed")
        openAddSheet(failed)
        enterClaudeMode(failed)
        sendFromComposer(failed, text: "dolce al cocco")
        XCTAssertTrue(element(failed, "assistant.card.0.retry").waitForExistence(timeout: 15))
        XCTAssertTrue(staticText(failed, containing: "Una fonte non ha risposto: niente stima automatica.").exists)
        XCTAssertFalse(element(failed, "badge.estimate").exists)
        XCTAssertEqual(calls(failed), "1")
        element(failed, "assistant.card.0.estimate").tap()
        XCTAssertTrue(element(failed, "badge.estimate").waitForExistence(timeout: 15))
        XCTAssertEqual(calls(failed), "2")
        element(failed, "assistant.card.0.ok").tap()
        XCTAssertTrue(element(failed, "assistant.recap").waitForExistence(timeout: 10))
        failed.terminate()
    }
}
