import XCTest

/// Screenshot tour for T074 (spec 002 reaudit).
///
/// Skipped unless `SHOT_APPEARANCE` is set, so the normal test run skips it. Run it with, for example:
///
///     xcrun simctl ui <udid> appearance dark
///     xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large
///     TEST_RUNNER_SHOT_APPEARANCE=dark TEST_RUNNER_SHOT_SIZE=ax xcodebuild test ... \
///         -only-testing:SvotaoUITests/ScreenshotTourUITests
///
/// `SHOT_SIZE` is `default` (when unset) or `ax`. PNGs go to `<hostRoot>/<appearance>-<size>/NN-screen.png`.
/// Each screen starts from a fresh launch, so a missing screen only skips that one capture: it is printed
/// as `TOUR SKIP` and the test keeps going.
@MainActor
final class ScreenshotTourUITests: XCTestCase {
    private static let hostRoot = "/Users/vecho/Dev-Stuff/Projects/Personal/svotao/specs/002-ui-simplify-food-search/reaudit"

    /// Performs the navigation for one screen and returns true when the screen is on display.
    private typealias Step = (XCUIApplication) -> Bool

    func testScreenshotTour() throws {
        let env = ProcessInfo.processInfo.environment
        guard let appearance = env["SHOT_APPEARANCE"] else {
            throw XCTSkip("Screenshot tour runs only with SHOT_APPEARANCE set (see the file header).")
        }
        let size = env["SHOT_SIZE"] ?? "default"
        let folder = URL(fileURLWithPath: Self.hostRoot, isDirectory: true)
            .appendingPathComponent("\(appearance)-\(size)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let screens: [(name: String, reach: Step)] = [
            ("diary", { app in app.buttons["diary.addFood"].waitForExistence(timeout: 10) }),
            ("add-sheet-idle", { app in Self.openAddSheet(app) }),
            ("add-sheet-yog", { app in
                guard Self.openAddSheet(app) else { return false }
                Self.searchField(app).typeText("yog")
                return app.staticTexts["Yogurt greco 0%"].waitForExistence(timeout: 5)
            }),
            ("log-food-yogurt", { app in
                guard Self.openAddSheet(app) else { return false }
                Self.searchField(app).typeText("yog")
                guard Self.tap("Yogurt greco 0%", in: app) else { return false }
                return Self.waitForTitle("Registra", in: app)
            }),
            ("add-sheet-more-menu", { app in Self.openMoreMenu(app) }),
            ("manual-food-form", { app in
                guard Self.openMoreMenu(app), Self.tap("Inserisci a mano", in: app) else { return false }
                return Self.waitForTitle("Alimento", in: app)
            }),
            ("recipes-list", { app in
                guard Self.openMoreMenu(app), Self.tap("Ricette", in: app) else { return false }
                return Self.waitForTitle("Ricette", in: app)
            }),
            ("recipe-editor-new", { app in
                guard Self.openMoreMenu(app), Self.tap("Ricette", in: app),
                      Self.waitForTitle("Ricette", in: app), Self.tap("Nuova ricetta", in: app)
                else { return false }
                return Self.waitForTitle("Nuova ricetta", in: app)
            }),
            // The camera is not available in the simulator: the screen shows whatever the flow prints there.
            ("label-scan", { app in
                guard Self.openAddSheet(app), Self.tap("Scansiona etichetta", in: app) else { return false }
                return Self.waitForTitle("Scansiona etichetta", in: app)
            }),
            ("progress", { app in Self.selectTab("Progressi", in: app) && Self.waitForTitle("Progressi", in: app) }),
            ("weight-entry", { app in
                guard Self.selectTab("Progressi", in: app), Self.tap("Registra peso", in: app) else { return false }
                return Self.waitForTitle("Registra peso", in: app)
            }),
            ("settings", { app in Self.selectTab("Impostazioni", in: app) && Self.waitForTitle("Impostazioni", in: app) }),
            ("targets", { app in Self.openSettingsRow("Obiettivi", title: "Obiettivi", in: app) }),
            ("reminders", { app in Self.openSettingsRow("Promemoria", title: "Promemoria", in: app) }),
            ("backup-data", { app in Self.openSettingsRow("Backup e importazione", title: "Backup e dati", in: app) }),
            ("health", { app in Self.openSettingsRow("Salute", title: "Salute", in: app) }),
            ("about", { app in Self.openSettingsRow("Informazioni", title: "Informazioni", in: app) }),
            // Stops at the first screen of the erase flow. The destructive buttons are never tapped.
            ("erase-all", { app in Self.openSettingsRow("Cancella tutti i dati", title: "Cancella dati", in: app) }),
            ("debug-menu", { app in Self.openSettingsRow("Debug", title: "Debug", in: app) }),
            ("debug-simulate-barcode", { app in
                guard Self.openSettingsRow("Debug", title: "Debug", in: app),
                      Self.tap("Simula codice a barre", in: app)
                else { return false }
                return true
            }),
        ]

        for (offset, screen) in screens.enumerated() {
            let index = offset + 1
            let app = Self.relaunch()
            guard screen.reach(app) else {
                print("TOUR SKIP \(String(format: "%02d", index))-\(screen.name): not reachable")
                continue
            }
            // Let animations and sheet transitions settle before the capture.
            Thread.sleep(forTimeInterval: 1.0)
            let file = folder.appendingPathComponent("\(String(format: "%02d", index))-\(screen.name).png")
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
            print("TOUR SHOT: \(file.path)")
            app.terminate()
        }
    }

    // MARK: - Helpers

    private static func relaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        return app
    }

    /// Opens the Add sheet from the diary toolbar and waits for its collapsed bottom-bar search icon.
    private static func openAddSheet(_ app: XCUIApplication) -> Bool {
        let add = app.buttons["diary.addFood"]
        guard add.waitForExistence(timeout: 10) else { return false }
        add.tap()
        return app.buttons["Cerca"].waitForExistence(timeout: 6) || app.searchFields.firstMatch.exists
    }

    /// The search field. Search starts collapsed, so tap the "Cerca" icon first when the field is not shown.
    private static func searchField(_ app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        return field
    }

    /// Add sheet, then the bottom "Altro" menu opened.
    private static func openMoreMenu(_ app: XCUIApplication) -> Bool {
        guard openAddSheet(app), tap("Altro", in: app) else { return false }
        return app.buttons["Inserisci a mano"].waitForExistence(timeout: 4)
            || app.menuItems["Inserisci a mano"].waitForExistence(timeout: 2)
    }

    /// Custom tab bar item (SvotaoTabBar), addressed by identifier.
    private static func tabIdentifier(_ name: String) -> String {
        switch name {
        case "Diario": "tab.diary"
        case "Progressi": "tab.progress"
        default: "tab.settings"
        }
    }

    private static func selectTab(_ name: String, in app: XCUIApplication) -> Bool {
        let tab = app.buttons[Self.tabIdentifier(name)]
        guard tab.waitForExistence(timeout: 6) else { return false }
        tab.tap()
        return true
    }

    /// Settings root, then one row by its label.
    private static func openSettingsRow(_ label: String, title: String, in app: XCUIApplication) -> Bool {
        guard selectTab("Impostazioni", in: app), tap(label, in: app) else { return false }
        return waitForTitle(title, in: app)
    }

    /// Taps a button, menu item, cell or text with this label. Swipes up to bring rows below the fold into view.
    private static func tap(_ label: String, in app: XCUIApplication) -> Bool {
        for attempt in 0..<4 {
            let candidates = [
                app.buttons[label], app.menuItems[label], app.cells.buttons[label], app.staticTexts[label],
            ]
            for candidate in candidates where candidate.waitForExistence(timeout: 1) && candidate.isHittable {
                candidate.tap()
                return true
            }
            if attempt < 3 { app.swipeUp() }
        }
        print("TOUR tap failed: \(label)")
        return false
    }

    private static func waitForTitle(_ title: String, in app: XCUIApplication) -> Bool {
        app.navigationBars[title].waitForExistence(timeout: 6)
            || app.staticTexts[title].waitForExistence(timeout: 1)
    }
}
