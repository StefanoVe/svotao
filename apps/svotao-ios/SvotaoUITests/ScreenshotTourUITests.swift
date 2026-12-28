import XCTest

@MainActor
final class ScreenshotTourUITests: XCTestCase {
    private static let hostRoot = "/Users/vecho/Dev-Stuff/Projects/Personal/svotao/specs/002-ui-simplify-food-search/reaudit"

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
            ("targets", { app in Self.openSettingsRow("settings.targets", title: "Obiettivi", in: app) }),
            ("reminders", { app in Self.openSettingsRow("settings.reminders", title: "Promemoria", in: app) }),
            ("backup-data", { app in Self.openSettingsRow("settings.backup", title: "Backup e dati", in: app) }),
            ("health", { app in Self.openSettingsRow("settings.health", title: "Salute", in: app) }),
            ("about", { app in Self.openSettingsRow("settings.about", title: "Informazioni", in: app) }),
            ("erase-all", { app in Self.openSettingsRow("settings.erase", title: "Cancella dati", in: app) }),
            ("debug-menu", { app in Self.openSettingsRow("settings.debug", title: "Debug", in: app) }),
            ("debug-simulate-barcode", { app in
                guard Self.openSettingsRow("settings.debug", title: "Debug", in: app),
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
            Thread.sleep(forTimeInterval: 1.0)
            let file = folder.appendingPathComponent("\(String(format: "%02d", index))-\(screen.name).png")
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
            print("TOUR SHOT: \(file.path)")
            app.terminate()
        }
    }

    private static func relaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        return app
    }

    private static func openAddSheet(_ app: XCUIApplication) -> Bool {
        let add = app.buttons["diary.addFood"]
        guard add.waitForExistence(timeout: 10) else { return false }
        add.tap()
        return app.buttons["Cerca"].waitForExistence(timeout: 6) || app.searchFields.firstMatch.exists
    }

    private static func searchField(_ app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2), app.buttons["Cerca"].waitForExistence(timeout: 3) {
            app.buttons["Cerca"].tap()
        }
        return field
    }

    private static func openMoreMenu(_ app: XCUIApplication) -> Bool {
        guard openAddSheet(app), tap("Altro", in: app) else { return false }
        return app.buttons["Inserisci a mano"].waitForExistence(timeout: 4)
            || app.menuItems["Inserisci a mano"].waitForExistence(timeout: 2)
    }

    private static func selectTab(_ name: String, in app: XCUIApplication) -> Bool {
        let tab = app.tabBars.buttons[name]
        guard tab.waitForExistence(timeout: 6) else { return false }
        tab.tap()
        return true
    }

    private static func openSettingsRow(_ identifier: String, title: String, in app: XCUIApplication) -> Bool {
        guard selectTab("Impostazioni", in: app), revealSettingsRow(identifier, in: app) else { return false }
        app.descendants(matching: .any)[identifier].firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        return waitForTitle(title, in: app)
    }

    private static func revealSettingsRow(_ identifier: String, in app: XCUIApplication) -> Bool {
        let row = app.descendants(matching: .any)[identifier].firstMatch
        let tabBar = app.tabBars.firstMatch
        for swipe in 0...8 {
            if row.exists, row.isHittable, row.frame.maxY < tabBar.frame.minY { return true }
            guard swipe < 8 else { break }
            app.swipeUp(velocity: .slow)
        }
        print("TOUR row not reachable: \(identifier)")
        return false
    }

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
