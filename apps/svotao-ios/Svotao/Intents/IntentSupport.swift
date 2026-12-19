import AppIntents
import Foundation
import NutritionCore
import SwiftData
import WidgetKit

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

enum RepeatDay: String, AppEnum {
    case yesterday, sameWeekdayLastWeek

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Giorno" }
    static var caseDisplayRepresentations: [RepeatDay: DisplayRepresentation] {
        [.yesterday: "Ieri", .sameWeekdayLastWeek: "Stesso giorno della settimana scorsa"]
    }
}

enum ScanMode: String, AppEnum {
    case label, barcode

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Scanner" }
    static var caseDisplayRepresentations: [ScanMode: DisplayRepresentation] {
        [.label: "Etichetta", .barcode: "Codice a barre"]
    }
}

@MainActor
enum IntentStore {
    static func openContainer() throws -> ModelContainer {
        try PersistenceController.makeShared()
    }

    static func didWrite() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    static var waterTrackerEnabled: Bool {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
            .object(forKey: "tracker.waterEnabled") as? Bool ?? true
    }
}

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
