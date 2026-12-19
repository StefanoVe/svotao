import XCTest

@MainActor
final class DiaryRedesignUITests: XCTestCase {
    private func launchSeeded() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTesting", "-uiTestingDiarySeed",
            "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
        ]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }

    @discardableResult
    private func scrollToTop(_ app: XCUIApplication, maxSwipes: Int = 6) -> Bool {
        let strip = element(app, "diary.weekStrip")
        var swipes = 0
        while !(strip.exists && strip.isHittable) && swipes < maxSwipes {
            app.swipeDown()
            swipes += 1
        }
        return strip.exists && strip.isHittable
    }

    private func entryRow(_ app: XCUIApplication, prefix: String = "") -> XCUIElement {
        let rows = app.descendants(matching: .any).matching(identifier: "diary.entry")
        if prefix.isEmpty { return rows.firstMatch }
        return rows.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func dragList(_ app: XCUIApplication, fromY: CGFloat, toY: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    @discardableResult
    private func scrollToEntryRow(_ app: XCUIApplication, prefix: String = "", maxSwipes: Int = 6) -> XCUIElement {
        let row = entryRow(app, prefix: prefix)
        if row.exists && row.isHittable { return row }
        for _ in 0..<maxSwipes {
            dragList(app, fromY: 0.7, toY: 0.4)
            if row.exists && row.isHittable { return row }
        }
        for _ in 0..<(maxSwipes * 2) {
            dragList(app, fromY: 0.4, toY: 0.7)
            if row.exists && row.isHittable { return row }
        }
        return row
    }

    private func expandMealCard(_ app: XCUIApplication, slot: String) {
        let card = element(app, "diary.meal.\(slot)")
        XCTAssertTrue(scrollTo(app, card), "missing meal card \(slot)")
        card.tap()
        XCTAssertTrue(waitUntil { headerValue(element(app, "diary.meal.\(slot)")) == "espanso" }, "\(slot) did not expand")
    }

    private func dismissNavigation(_ app: XCUIApplication, title: String) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "no navigation bar \"\(title)\" to close")
        let closeNames = ["Chiudi", "Annulla", "Close", "Cancel"]
        for _ in 0..<3 {
            let named = bar.buttons.allElementsBoundByIndex.first { closeNames.contains($0.label) }
            (named ?? bar.buttons.element(boundBy: 0)).tap()
            if waitUntil(timeout: 2, { !app.navigationBars[title].exists }) { return }
        }
        XCTFail("\"\(title)\" did not close")
    }

    private func dayDate(offset: Int) -> Date {
        let start = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: offset, to: start) ?? start
    }

    private func dayChipID(offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "diary.day." + formatter.string(from: dayDate(offset: offset))
    }

    private func dayChip(_ app: XCUIApplication, offset: Int) -> XCUIElement {
        element(app, dayChipID(offset: offset))
    }

    @discardableResult
    private func revealDayChip(_ app: XCUIApplication, offset: Int, maxSwipes: Int = 12) -> XCUIElement {
        let chip = dayChip(app, offset: offset)
        let strip = element(app, "diary.weekStrip")
        let screenWidth = app.windows.firstMatch.frame.width
        var swipes = 0
        while !(chip.exists && chip.isHittable) && swipes < maxSwipes {
            let showLater = chip.exists ? chip.frame.midX > screenWidth : offset > 0
            if showLater {
                strip.swipeLeft()
            } else {
                strip.swipeRight()
            }
            swipes += 1
        }
        return chip
    }

    @discardableResult
    private func scrollTo(_ app: XCUIApplication, _ element: XCUIElement, requireHittable: Bool = true) -> Bool {
        func isReady() -> Bool {
            element.exists && (!requireHittable || element.isHittable)
        }
        if isReady() { return true }
        for _ in 0..<10 {
            app.swipeUp()
            if isReady() { return true }
        }
        for _ in 0..<20 {
            app.swipeDown()
            if isReady() { return true }
        }
        return isReady()
    }

    private func openBreakdown(_ app: XCUIApplication) {
        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        goal.tap()
        XCTAssertTrue(element(app, "breakdown.screen").waitForExistence(timeout: 5))
    }

    private func entryRowCount(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(identifier: "diary.entry").count
    }

    private func headerValue(_ element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    private func kcal(in label: String) -> Int? {
        guard let range = label.range(of: #"\d+ kcal"#, options: .regularExpression) else { return nil }
        return Int(label[range].prefix { $0.isNumber })
    }

    private func goalEaten(in label: String) -> Int? {
        guard let range = label.range(of: #"Calorie, \d+"#, options: .regularExpression) else { return nil }
        return Int(label[range].dropFirst("Calorie, ".count))
    }

    private func rowText(_ row: XCUIElement) -> String {
        ([row.label] + row.staticTexts.allElementsBoundByIndex.map { $0.label }).joined(separator: " | ")
    }

    private func assertHeaderGoalAndTiles(_ app: XCUIApplication, goal: XCUIElement) {
        XCTAssertTrue(app.navigationBars["Oggi"].waitForExistence(timeout: 10))
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        XCTAssertEqual(goal.label, "Calorie, 2150 su 2172, 22 rimaste")

        let protein = element(app, "diary.macro.protein")
        XCTAssertTrue(protein.waitForExistence(timeout: 10))
        XCTAssertEqual(protein.label, "Proteine, 74 grammi registrati")

        let carbs = element(app, "diary.macro.carbs")
        XCTAssertTrue(carbs.waitForExistence(timeout: 10))
        XCTAssertEqual(carbs.label, "Carboidrati, 305 grammi registrati, 2 oltre l'obiettivo")

        let fat = element(app, "diary.macro.fat")
        XCTAssertTrue(fat.waitForExistence(timeout: 10))
        XCTAssertEqual(fat.label, "Grassi, 76 grammi registrati, 4 oltre l'obiettivo")
    }

    private func assertSeededCardsStartCollapsed(_ app: XCUIApplication) {
        XCTAssertEqual(entryRowCount(app), 0, "no entry rows should be visible on first display")
        for slot in ["breakfast", "lunch", "dinner", "snack"] {
            let card = element(app, "diary.meal.\(slot)")
            XCTAssertTrue(scrollTo(app, card), "missing meal card \(slot)")
            XCTAssertEqual(headerValue(card), "compresso", "\(slot) should start collapsed")
        }
        XCTAssertEqual(entryRowCount(app), 0)

        let lunch = element(app, "diary.meal.lunch")
        XCTAssertTrue(scrollTo(app, lunch))
        XCTAssertTrue(lunch.label.hasSuffix("5 alimenti"), "lunch label: \(lunch.label)")
    }

    private func expandEditAndDeleteEntries(_ app: XCUIApplication, goal: XCUIElement) {
        let lunch = element(app, "diary.meal.lunch")
        XCTAssertTrue(scrollTo(app, lunch))
        lunch.tap()
        XCTAssertTrue(waitUntil { headerValue(element(app, "diary.meal.lunch")) == "espanso" }, "lunch did not expand")
        XCTAssertTrue(scrollToEntryRow(app).exists, "expanded lunch shows no entry rows")
        XCTAssertTrue(scrollTo(app, element(app, "diary.meal.lunch")))
        element(app, "diary.meal.lunch").tap()
        XCTAssertTrue(waitUntil { headerValue(element(app, "diary.meal.lunch")) == "compresso" }, "lunch did not collapse")
        XCTAssertTrue(waitUntil { entryRowCount(app) == 0 }, "entry rows remain after collapse")

        expandMealCard(app, slot: "lunch")
        let firstLunchRow = scrollToEntryRow(app)
        XCTAssertTrue(firstLunchRow.isHittable, "no hittable entry row in lunch")
        firstLunchRow.tap()
        XCTAssertTrue(app.navigationBars["Modifica"].waitForExistence(timeout: 5))
        dismissNavigation(app, title: "Modifica")

        XCTAssertTrue(scrollTo(app, element(app, "diary.meal.lunch")))
        guard let lunchBefore = kcal(in: element(app, "diary.meal.lunch").label) else {
            return XCTFail("no kcal in lunch label: \(element(app, "diary.meal.lunch").label)")
        }
        let lunchRow = scrollToEntryRow(app)
        XCTAssertTrue(lunchRow.isHittable, "no hittable entry row in lunch")
        lunchRow.swipeLeft()
        let lunchDelete = app.buttons["Elimina"].firstMatch
        XCTAssertTrue(lunchDelete.waitForExistence(timeout: 3))
        lunchDelete.tap()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 1), "deleting an entry must not show an alert")
        XCTAssertTrue(scrollTo(app, element(app, "diary.meal.lunch"), requireHittable: false), "lunch card not on screen after delete")
        XCTAssertTrue(
            waitUntil { (kcal(in: element(app, "diary.meal.lunch").label) ?? Int.max) < lunchBefore },
            "lunch kcal did not drop below \(lunchBefore): \"\(element(app, "diary.meal.lunch").label)\"")
        XCTAssertTrue(scrollTo(app, goal, requireHittable: false), "goal card not on screen after the delete")
        XCTAssertTrue(waitUntil { (goalEaten(in: goal.label) ?? Int.max) < 2150 },
                      "goal card did not drop below 2150 after the delete: \"\(goal.label)\"")

        expandMealCard(app, slot: "breakfast")
        let oats = scrollToEntryRow(app, prefix: "Fiocchi d'avena")
        XCTAssertTrue(oats.isHittable, "no hittable oats row in breakfast")
        oats.swipeLeft()
        XCTAssertTrue(app.buttons["Elimina"].firstMatch.waitForExistence(timeout: 3))
        oats.swipeRight()
        XCTAssertTrue(scrollToTop(app), "week strip not back on screen")
        XCTAssertEqual(goal.label, "Calorie, 2101 su 2172, 71 rimaste")
        XCTAssertTrue(revealDayChip(app, offset: 0).isSelected, "today's chip lost its selection")

        let fat = element(app, "diary.macro.fat")
        XCTAssertTrue(fat.waitForExistence(timeout: 10))
        XCTAssertTrue(fat.label.contains("oltre l'obiettivo"))
        let olive = scrollToEntryRow(app, prefix: "Olio d'oliva")
        XCTAssertTrue(olive.isHittable, "no hittable diary entry for olive oil")
        olive.swipeLeft()
        let oliveDelete = app.buttons["Elimina"].firstMatch
        XCTAssertTrue(oliveDelete.waitForExistence(timeout: 3))
        oliveDelete.tap()
        XCTAssertTrue(scrollToTop(app), "week strip not back on screen after delete")
        let fatAfter = element(app, "diary.macro.fat")
        XCTAssertTrue(scrollTo(app, fatAfter), "fat tile not on screen after delete")
        XCTAssertTrue(waitUntil {
            let label = fatAfter.label
            return label.hasPrefix("Grassi,") && label.contains("grammi registrati")
        }, "fat tile label was \"\(fatAfter.label)\"")

        XCTAssertTrue(scrollToEntryRow(app).isHittable, "no hittable entry row after expanding")
        app.tabBars.buttons["Progressi"].tap()
        app.tabBars.buttons["Diario"].tap()
        XCTAssertTrue(scrollToTop(app), "week strip not on screen after the tab switch")
        XCTAssertTrue(element(app, "diary.goalCard").waitForExistence(timeout: 10))
        let breakfastAgain = element(app, "diary.meal.breakfast")
        XCTAssertTrue(scrollTo(app, breakfastAgain, requireHittable: false))
        XCTAssertEqual(headerValue(breakfastAgain), "espanso", "breakfast lost its expanded state")
        let lunchAgain = element(app, "diary.meal.lunch")
        XCTAssertTrue(scrollTo(app, lunchAgain, requireHittable: false))
        XCTAssertEqual(headerValue(lunchAgain), "espanso", "lunch lost its expanded state")
        XCTAssertTrue(scrollToEntryRow(app).waitForExistence(timeout: 3), "entry rows gone after the tab switch")

        XCTAssertTrue(scrollToTop(app), "week strip not on screen before the sheet deletes")
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        let eatenBeforeSheetDeletes = goalEaten(in: goal.label) ?? Int.max
        for pass in 1...2 {
            let row = scrollToEntryRow(app)
            XCTAssertTrue(row.isHittable, "no hittable entry row for sheet delete \(pass)")
            row.tap()
            XCTAssertTrue(app.navigationBars["Modifica"].waitForExistence(timeout: 5),
                          "editor did not open for sheet delete \(pass)")
            let sheetDelete = app.buttons["Elimina voce"]
            var swipes = 0
            while !(sheetDelete.exists && sheetDelete.isHittable) && swipes < 4 {
                app.swipeUp()
                swipes += 1
            }
            XCTAssertTrue(sheetDelete.isHittable, "Elimina voce not hittable for sheet delete \(pass)")
            sheetDelete.tap()
            XCTAssertTrue(waitUntil { !app.navigationBars["Modifica"].exists },
                          "editor still open after sheet delete \(pass)")
        }
        XCTAssertEqual(app.state, .runningForeground, "app is not running after two sheet deletes")
        XCTAssertTrue(scrollToTop(app), "week strip not on screen after the sheet deletes")
        XCTAssertTrue(waitUntil { (goalEaten(in: goal.label) ?? Int.max) < eatenBeforeSheetDeletes },
                      "goal card eaten total did not drop after two sheet deletes: \"\(goal.label)\"")
    }

    private func assertBreakdownToday(_ app: XCUIApplication) {
        openBreakdown(app)
        let ids = [
            "breakdown.gauge",
            "breakdown.row.protein", "breakdown.row.carbs", "breakdown.row.fat",
            "breakdown.row.water",
            "breakdown.row.saturatedFat", "breakdown.row.sugars", "breakdown.row.fiber", "breakdown.row.salt",
        ]
        for id in ids {
            let row = element(app, id)
            XCTAssertTrue(scrollTo(app, row, requireHittable: false), "missing \(id)")
        }

        let forbidden = ["punteggio", "score", "ottimo", "voto"]
        func assertNoForbiddenWording(_ stage: String) {
            let texts = app.staticTexts.allElementsBoundByIndex.map { $0.label }
            for text in texts {
                for word in forbidden {
                    XCTAssertFalse(text.localizedCaseInsensitiveContains(word), "\(stage): \"\(text)\" contains \"\(word)\"")
                }
            }
        }
        scrollTo(app, element(app, "breakdown.gauge"), requireHittable: false)
        assertNoForbiddenWording("top")
        XCTAssertTrue(scrollTo(app, element(app, "breakdown.row.salt"), requireHittable: false))
        assertNoForbiddenWording("bottom")

        let fiberToday = element(app, "breakdown.row.fiber")
        XCTAssertTrue(scrollTo(app, fiberToday, requireHittable: false))
        let todayText = rowText(fiberToday)
        XCTAssertNotNil(todayText.range(of: #"\d"#, options: .regularExpression), "today's fibre should be a number: \(todayText)")
        XCTAssertFalse(todayText.contains("—"), "today's fibre should not be a dash: \(todayText)")

        let editTargets = element(app, "breakdown.editTargets")
        XCTAssertTrue(scrollTo(app, editTargets))
        editTargets.tap()
        XCTAssertTrue(app.navigationBars["Obiettivi"].waitForExistence(timeout: 10), "targets screen did not open from the breakdown")
        dismissNavigation(app, title: "Obiettivi")
        XCTAssertTrue(element(app, "breakdown.screen").waitForExistence(timeout: 5), "breakdown not back after the targets screen")

        dismissNavigation(app, title: "Dettaglio del giorno")
        XCTAssertTrue(element(app, "diary.goalCard").waitForExistence(timeout: 5))
    }

    private func assertYesterdayStartsCollapsed(_ app: XCUIApplication) {
        let yesterday = revealDayChip(app, offset: -1)
        XCTAssertTrue(yesterday.waitForExistence(timeout: 5))
        yesterday.tap()
        XCTAssertTrue(scrollToTop(app), "week strip not on screen after changing the day")
        let breakfast = element(app, "diary.meal.breakfast")
        XCTAssertTrue(scrollTo(app, breakfast, requireHittable: false), "missing breakfast card after changing the day")
        XCTAssertTrue(waitUntil { headerValue(element(app, "diary.meal.breakfast")) == "compresso" }, "breakfast stayed expanded")
        XCTAssertTrue(waitUntil { entryRowCount(app) == 0 }, "entry rows stayed visible after the day changed")
    }

    private func assertBreakdownPastDays(_ app: XCUIApplication) {
        openBreakdown(app)
        XCTAssertTrue(app.navigationBars["Dettaglio del giorno"].waitForExistence(timeout: 5))
        dismissNavigation(app, title: "Dettaglio del giorno")
        XCTAssertTrue(app.navigationBars["Ieri"].waitForExistence(timeout: 5), "back did not return to yesterday")
        XCTAssertTrue(dayChip(app, offset: -1).isSelected, "the selected day changed")

        let threeDaysAgo = revealDayChip(app, offset: -3)
        XCTAssertTrue(threeDaysAgo.waitForExistence(timeout: 5))
        threeDaysAgo.tap()
        openBreakdown(app)
        let fiberPast = element(app, "breakdown.row.fiber")
        XCTAssertTrue(scrollTo(app, fiberPast, requireHittable: false))
        let pastText = rowText(fiberPast)
        XCTAssertTrue(pastText.contains("—") || pastText.contains("non indicato"), "day −3 fibre: \(pastText)")
        XCTAssertNil(pastText.range(of: #"\d"#, options: .regularExpression), "day −3 fibre shows a number: \(pastText)")
        dismissNavigation(app, title: "Dettaglio del giorno")
    }

    private func assertBreakfastCopyMenuOpens(_ app: XCUIApplication) {
        let breakfast = element(app, "diary.meal.breakfast")
        XCTAssertTrue(scrollTo(app, breakfast))
        breakfast.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Copia da un altro giorno"].waitForExistence(timeout: 3))
    }

    func testSeededDayFlow() {
        let app = launchSeeded()
        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        assertHeaderGoalAndTiles(app, goal: goal)
        assertSeededCardsStartCollapsed(app)
        expandEditAndDeleteEntries(app, goal: goal)
        assertBreakdownToday(app)
        assertYesterdayStartsCollapsed(app)
        assertBreakdownPastDays(app)
        assertBreakfastCopyMenuOpens(app)
    }

    private func checkWeekStrip(_ app: XCUIApplication, goal: XCUIElement) {
        XCTAssertEqual(goal.label, "Calorie, 2150 su 2172, 22 rimaste")
        XCTAssertFalse(element(app, "diary.today").exists, "\"Oggi\" should be absent on today")

        for offset in [0, -1, -3, -5] {
            let chip = revealDayChip(app, offset: offset)
            XCTAssertTrue(chip.waitForExistence(timeout: 5), "missing chip \(offset)")
            XCTAssertTrue(chip.label.contains("ha voci"), "offset \(offset) label: \(chip.label)")
        }
        for offset in [-2, -4, -6] {
            let chip = revealDayChip(app, offset: offset)
            XCTAssertTrue(chip.waitForExistence(timeout: 5), "missing chip \(offset)")
            XCTAssertFalse(chip.label.contains("ha voci"), "offset \(offset) label: \(chip.label)")
        }

        let future = revealDayChip(app, offset: 2)
        XCTAssertTrue(future.waitForExistence(timeout: 5), "missing chip for +2")
        let dayNumber = Calendar.current.component(.day, from: dayDate(offset: 2))
        XCTAssertTrue(future.label.contains(String(dayNumber)), "label: \(future.label)")
        XCTAssertFalse(future.label.contains("ha voci"), "label: \(future.label)")
        XCTAssertFalse(future.label.contains("oggi"), "label: \(future.label)")
        XCTAssertTrue(future.isEnabled, "a future chip must not be disabled")

        let yesterday = revealDayChip(app, offset: -1)
        XCTAssertTrue(yesterday.waitForExistence(timeout: 5))
        yesterday.tap()
        XCTAssertTrue(waitUntil { goal.label.hasPrefix("Calorie, 284 su 2172") }, "goal label was \"\(goal.label)\"")
        XCTAssertTrue(element(app, "diary.today").waitForExistence(timeout: 5),
                      "\"Oggi\" should appear after selecting another day")

        let threeDaysAgo = revealDayChip(app, offset: -3)
        XCTAssertTrue(threeDaysAgo.waitForExistence(timeout: 5))
        threeDaysAgo.tap()
        XCTAssertTrue(waitUntil { goal.label.hasPrefix("Calorie, 596 su 2172") }, "goal label was \"\(goal.label)\"")

        let yesterdayAgain = revealDayChip(app, offset: -1)
        XCTAssertTrue(yesterdayAgain.waitForExistence(timeout: 5))
        yesterdayAgain.tap()
        XCTAssertTrue(waitUntil { goal.label.hasPrefix("Calorie, 284 su 2172") })

        let strip = element(app, "diary.weekStrip")
        strip.swipeRight()
        let sevenDaysAgo = dayChip(app, offset: -7)
        XCTAssertTrue(waitUntil { sevenDaysAgo.exists && sevenDaysAgo.isHittable }, "the strip did not page back")
        XCTAssertTrue(goal.label.hasPrefix("Calorie, 284 su 2172"), "selection changed while paging")

        strip.swipeLeft()
        XCTAssertTrue(scrollToTop(app), "week strip not back on screen")
        let selectedAgain = revealDayChip(app, offset: -1)
        XCTAssertTrue(waitUntil { selectedAgain.exists && selectedAgain.isHittable }, "selected chip not back on screen")
        XCTAssertTrue(selectedAgain.isSelected, "chip for yesterday lost its selection")
        XCTAssertTrue(scrollTo(app, goal), "goal card not on screen at the top")
        XCTAssertTrue(waitUntil { goal.label.hasPrefix("Calorie, 284 su 2172") }, "goal label was \"\(goal.label)\"")

        let todayButton = element(app, "diary.today")
        XCTAssertTrue(todayButton.waitForExistence(timeout: 5), "\"Oggi\" should appear after selecting another day")
        todayButton.tap()
        XCTAssertTrue(waitUntil { !element(app, "diary.today").exists }, "\"Oggi\" should disappear on today")
        XCTAssertTrue(waitUntil { goal.label == "Calorie, 2150 su 2172, 22 rimaste" }, "goal label was \"\(goal.label)\"")
    }

    private func checkEmptyDayMealCards(_ app: XCUIApplication) {
        let lunchAdd = element(app, "diary.addMeal.lunch")
        XCTAssertTrue(lunchAdd.waitForExistence(timeout: 10))
        XCTAssertTrue(lunchAdd.isHittable, "diary.addMeal.lunch must be hittable without scrolling")

        for slot in ["breakfast", "lunch", "dinner", "snack"] {
            let card = element(app, "diary.meal.\(slot)")
            XCTAssertTrue(scrollTo(app, card, requireHittable: false), "missing meal card \(slot)")
            XCTAssertTrue(card.label.contains("0 kcal"), "\(slot) label: \(card.label)")
            XCTAssertTrue(scrollTo(app, element(app, "diary.addMeal.\(slot)"), requireHittable: false))
        }
        XCTAssertEqual(entryRowCount(app), 0, "an empty day should show no entry rows")

        XCTAssertTrue(scrollTo(app, lunchAdd))
        lunchAdd.tap()
        XCTAssertTrue(app.navigationBars["Pranzo"].waitForExistence(timeout: 5))
        dismissNavigation(app, title: "Pranzo")

        let dinnerAdd = element(app, "diary.addMeal.dinner")
        XCTAssertTrue(scrollTo(app, dinnerAdd))
        dinnerAdd.tap()
        XCTAssertTrue(app.navigationBars["Cena"].waitForExistence(timeout: 5))
        let meal = app.buttons["addFood.meal"]
        XCTAssertTrue(meal.waitForExistence(timeout: 5))
        XCTAssertTrue(meal.label.contains("Cena"), "label: \(meal.label)")
        dismissNavigation(app, title: "Cena")

        let breakfast = element(app, "diary.meal.breakfast")
        XCTAssertTrue(scrollTo(app, breakfast))
        breakfast.tap()
        XCTAssertTrue(app.navigationBars["Colazione"].waitForExistence(timeout: 5), "empty meal tap did not open Add")
        dismissNavigation(app, title: "Colazione")
        XCTAssertEqual(headerValue(element(app, "diary.meal.breakfast")), "")
        XCTAssertEqual(entryRowCount(app), 0)
    }

    private func checkWater(_ app: XCUIApplication) {
        let water = element(app, "diary.water")
        XCTAssertTrue(scrollTo(app, water))
        XCTAssertEqual(water.label, "Acqua, 500 su 2000 millilitri")

        let custom = element(app, "diary.water.custom")
        XCTAssertTrue(scrollTo(app, custom))
        custom.tap()
        let alert = app.alerts["Acqua (ml)"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText("300")
        alert.buttons["Aggiungi"].tap()
        XCTAssertTrue(waitUntil { element(app, "diary.water").label == "Acqua, 800 su 2000 millilitri" },
                      "water label was \"\(element(app, "diary.water").label)\"")

        let add = element(app, "diary.water.add250")
        XCTAssertTrue(scrollTo(app, add))
        add.tap()
        XCTAssertTrue(waitUntil { element(app, "diary.water").label == "Acqua, 1050 su 2000 millilitri" },
                      "water label was \"\(element(app, "diary.water").label)\"")
    }

    func testNavigationFlow() {
        let app = launchSeeded()
        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))

        let emptyDay = revealDayChip(app, offset: -2)
        XCTAssertTrue(emptyDay.waitForExistence(timeout: 5), "missing chip for the empty day")
        emptyDay.tap()
        checkEmptyDayMealCards(app)

        XCTAssertTrue(scrollToTop(app), "week strip not back on screen before returning to today")
        let todayButton = element(app, "diary.today")
        XCTAssertTrue(todayButton.waitForExistence(timeout: 5), "\"Oggi\" should appear after selecting another day")
        todayButton.tap()
        XCTAssertTrue(waitUntil { goal.label == "Calorie, 2150 su 2172, 22 rimaste" }, "goal label was \"\(goal.label)\"")

        checkWeekStrip(app, goal: goal)
        checkWater(app)
    }

    func testEnglishLargeTextFlow() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTesting", "-uiTestingDiarySeed",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()

        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        XCTAssertTrue(goal.label.contains("Calories"), "goal label: \(goal.label)")
        XCTAssertTrue(goal.label.contains("left"), "goal label: \(goal.label)")
        XCTAssertGreaterThan(goal.frame.width, 0)
        XCTAssertGreaterThan(goal.frame.height, 0)

        let protein = element(app, "diary.macro.protein")
        let carbs = element(app, "diary.macro.carbs")
        let fat = element(app, "diary.macro.fat")
        XCTAssertTrue(scrollTo(app, protein, requireHittable: false))
        XCTAssertTrue(scrollTo(app, carbs, requireHittable: false))
        XCTAssertTrue(scrollTo(app, fat, requireHittable: false))
        XCTAssertTrue(protein.waitForExistence(timeout: 10))
        XCTAssertTrue(protein.label.hasPrefix("Protein,"), "protein label: \(protein.label)")
        XCTAssertTrue(protein.label.contains("grams logged"), "protein label: \(protein.label)")
        XCTAssertLessThanOrEqual(protein.frame.maxY, carbs.frame.minY + 1, "protein and carbs are side by side")
        XCTAssertLessThanOrEqual(carbs.frame.maxY, fat.frame.minY + 1, "carbs and fat are side by side")

        XCTAssertTrue(scrollToTop(app), "week strip not back on screen before the day change")
        let yesterday = revealDayChip(app, offset: -1)
        XCTAssertTrue(yesterday.waitForExistence(timeout: 5))
        yesterday.tap()
        let today = element(app, "diary.today")
        XCTAssertTrue(today.waitForExistence(timeout: 5), "\"Today\" should appear after selecting another day")
        XCTAssertEqual(today.label, "Today")

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.current.timeZone
        let weekday = gregorian.component(.weekday, from: dayDate(offset: 0))
        let sundayOffset = 1 - weekday
        let sunday = revealDayChip(app, offset: sundayOffset)
        XCTAssertTrue(sunday.waitForExistence(timeout: 5), "missing chip for this week's Sunday")
        XCTAssertTrue(sunday.label.hasPrefix("Sunday"), "Sunday chip label: \(sunday.label)")
    }
}
