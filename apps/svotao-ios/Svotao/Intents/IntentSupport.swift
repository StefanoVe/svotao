import AppIntents
import Foundation
import NutritionCore
import SwiftData
import WidgetKit

// AppEnum conformances used by the intents (contracts/app-intents.md). The same files are compiled
// into the widget extension, so nothing here may depend on app-only types.

/// Meal slot choice for the intents. A separate AppEnum because App Intents metadata cannot be
/// generated for `MealSlot`, which is declared in another module (NutritionCore).
enum IntentMealSlot: String, AppEnum {
    case breakfast, lunch, dinner, snack

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Pasto" }
    static var caseDisplayRepresentations: [IntentMealSlot: DisplayRepresentation] {
        [
            .breakfast: "Colazione",
            .lunch: "Pranzo",
            .dinner: "Cena",
            .snack: "Spuntino",
        ]
    }

    var mealSlot: MealSlot {
        MealSlot(rawValue: rawValue) ?? .snack
    }
}

/// Unit choice for `LogFoodIntent` (g, ml or serving).
enum IntentUnit: String, AppEnum {
    case g, ml, serving

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Unità" }
    static var caseDisplayRepresentations: [IntentUnit: DisplayRepresentation] {
        [.g: "grammi", .ml: "millilitri", .serving: "porzione"]
    }

    var quantityUnit: QuantityUnit {
        switch self {
        case .g: .g
        case .ml: .ml
        case .serving: .serving
        }
    }
}

/// Which earlier day `RepeatMealIntent` copies from.
enum RepeatDay: String, AppEnum {
    case yesterday, sameWeekdayLastWeek

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Giorno" }
    static var caseDisplayRepresentations: [RepeatDay: DisplayRepresentation] {
        [.yesterday: "Ieri", .sameWeekdayLastWeek: "Stesso giorno della settimana scorsa"]
    }
}

/// Scanner mode for `OpenScannerIntent`.
enum ScanMode: String, AppEnum {
    case label, barcode

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Scanner" }
    static var caseDisplayRepresentations: [ScanMode: DisplayRepresentation] {
        [.label: "Etichetta", .barcode: "Codice a barre"]
    }
}

/// Opens the shared store (research R2). Each intent run opens its own container inside `perform()`.
@MainActor
enum IntentStore {
    static func openContainer() throws -> ModelContainer {
        try PersistenceController.makeShared()
    }

    /// Called after every diary write so the widgets show the new numbers (contract: Widgets).
    static func didWrite() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Device setting for the water tracker (App Group defaults, default on). The literal is the same as
    /// `AppDependencies.waterTrackerEnabledKey`, which is not compiled into the widget target.
    static var waterTrackerEnabled: Bool {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
            .object(forKey: "tracker.waterEnabled") as? Bool ?? true
    }
}

/// Hands a scanner request from an intent to the app. The intent runs in the app process when
/// `openAppWhenRun` is true, and the app reads and clears the value when it becomes active.
enum PendingScanStore {
    static let key = "svotao.pendingScan"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier) ?? .standard
    }

    static func set(_ mode: ScanMode) {
        defaults.set(mode.rawValue, forKey: key)
    }

    static func consume() -> ScanMode? {
        let raw = defaults.string(forKey: key)
        defaults.removeObject(forKey: key)
        return raw.flatMap(ScanMode.init(rawValue:))
    }
}

enum SvotaoIntentError: Error, CustomLocalizedStringResourceConvertible {
    case foodNotFound
    case noMealToRepeat

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .foodNotFound: "Alimento non trovato nella libreria."
        case .noMealToRepeat: "Nessun pasto da ripetere."
        }
    }
}
