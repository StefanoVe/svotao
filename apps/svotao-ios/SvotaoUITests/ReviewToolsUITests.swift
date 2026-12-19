import XCTest

@MainActor
final class ReviewToolsUITests: XCTestCase {
    private var openSamples: [Double] = []
    private var switchSamples: [Double] = []

    private func seededApp(language: String, locale: String, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-uiTestingDiarySeed"] + extraArguments
            + ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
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

    private func openBreakdown(_ app: XCUIApplication) {
        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        goal.tap()
        XCTAssertTrue(element(app, "breakdown.screen").waitForExistence(timeout: 5))
    }

    private func waitForLabelChange(_ element: XCUIElement, from old: String, timeout: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while element.label == old {
            if Date() >= end { return false }
        }
        return true
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func measureColdOpen() {
        let options = XCTMeasureOptions()
        options.iterationCount = 10
        options.invocationOptions = [.manuallyStop]
        openSamples = []
        measure(metrics: [XCTClockMetric()], options: options) {
            let app = seededApp(language: "it", locale: "it_IT")
            let start = Date()
            app.launch()
            if element(app, "diary.goalCard").waitForExistence(timeout: 10) {
                openSamples.append(Date().timeIntervalSince(start))
            } else {
                XCTFail("diary.goalCard did not appear after launch")
            }
            stopMeasuring()
            app.terminate()
        }
        print(perfReport(name: "cold open (T065)", samples: openSamples, budget: 1.0))
    }

    private func measureDaySwitchToYesterday() {
        let app = seededApp(language: "it", locale: "it_IT")
        app.launch()
        let goal = element(app, "diary.goalCard")
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        let todayLabel = goal.label
        XCTAssertTrue(revealDayChip(app, offset: -1).waitForExistence(timeout: 5))

        let options = XCTMeasureOptions()
        options.iterationCount = 10
        options.invocationOptions = [.manuallyStop]
        switchSamples = []
        measure(metrics: [XCTClockMetric()], options: options) {
            let before = goal.label
            let start = Date()
            dayChip(app, offset: -1).tap()
            if waitForLabelChange(goal, from: before) {
                switchSamples.append(Date().timeIntervalSince(start))
            } else {
                XCTFail("goal label did not change from \"\(before)\"")
            }
            stopMeasuring()

            element(app, "diary.today").tap()
            _ = waitUntil { goal.label == todayLabel }
            _ = revealDayChip(app, offset: -1)
        }
        print(perfReport(name: "day switch to yesterday (T065)", samples: switchSamples, budget: 0.3))
    }

    func testPerformanceDiary() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DIARY_TOOLS"] == "1", "review/perf tool; run with TEST_RUNNER_DIARY_TOOLS=1")
        measureColdOpen()
        measureDaySwitchToYesterday()
    }

    func testCaptureReviewScreenshots() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DIARY_TOOLS"] == "1", "review/perf tool; run with TEST_RUNNER_DIARY_TOOLS=1")

        let appearance = ProcessInfo.processInfo.environment["SHOT_APPEARANCE"] ?? "light"

        let itApp = seededApp(language: "it", locale: "it_IT")
        itApp.launch()
        openBreakdown(itApp)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        attachScreenshot(named: "breakdown-\(appearance)-default-it")

        itApp.terminate()
        let enApp = seededApp(language: "en", locale: "en_US")
        enApp.launch()
        openBreakdown(enApp)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        attachScreenshot(named: "breakdown-\(appearance)-default-en")

        enApp.terminate()
        let noTargets = seededApp(language: "it", locale: "it_IT", extraArguments: ["-uiTestingNoTargets"])
        noTargets.launch()
        XCTAssertTrue(element(noTargets, "diary.goalCard").waitForExistence(timeout: 10))
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        attachScreenshot(named: "diary-notargets-\(appearance)-default-it")
    }
}

private func percentile90(_ samples: [Double]) -> Double {
    let sorted = samples.sorted()
    guard !sorted.isEmpty else { return .nan }
    let rank = Int((0.9 * Double(sorted.count)).rounded(.up)) - 1
    return sorted[max(0, rank)]
}

private func perfReport(name: String, samples: [Double], budget: Double) -> String {
    let p90 = percentile90(samples)
    let raw = samples.map { String(format: "%.3f", $0) }.joined(separator: ", ")
    let verdict = p90 < budget ? "PASS" : "FAIL"
    return "PERF \(name): n=\(samples.count) samples=[\(raw)] p90=\(String(format: "%.3f", p90)) s "
        + "budget=\(String(format: "%.1f", budget)) s -> \(verdict)"
}
