import Foundation
import Testing
@testable import Svotao

/// Device-only evaluation of the free-text meal parser (T070, research R6).
/// It needs the on-device model, so it is skipped in the simulator and wherever the model is unavailable.
/// Matching is tolerant: names match by substring or shared stem, and quantities within 25%.
struct AssistantEvalTests {
    struct Expected {
        let name: String
        var quantity: Double?
        var unit: String?
    }

    struct EvalCase {
        let text: String
        let items: [Expected]
    }

    static let cases: [EvalCase] = [
        EvalCase(text: "Ho mangiato 80 g di pasta al pomodoro a pranzo",
                 items: [Expected(name: "pasta", quantity: 80, unit: "g")]),
        EvalCase(text: "A colazione un caffè e due biscotti",
                 items: [Expected(name: "caffè"), Expected(name: "biscott", quantity: 2)]),
        EvalCase(text: "Pranzo: 150 g di riso con 100 g di petto di pollo",
                 items: [Expected(name: "riso", quantity: 150, unit: "g"),
                         Expected(name: "pollo", quantity: 100, unit: "g")]),
        EvalCase(text: "Cena con una mela e 200 ml di latte",
                 items: [Expected(name: "mela"), Expected(name: "latte", quantity: 200, unit: "ml")]),
        EvalCase(text: "Ho bevuto 250 ml di succo d'arancia",
                 items: [Expected(name: "succo", quantity: 250, unit: "ml")]),
        EvalCase(text: "Spuntino: uno yogurt greco da 125 g",
                 items: [Expected(name: "yogurt", quantity: 125, unit: "g")]),
        EvalCase(text: "Mezzo avocado a cena",
                 items: [Expected(name: "avocado")]),
        EvalCase(text: "Due uova strapazzate e una fetta di pane integrale",
                 items: [Expected(name: "uov", quantity: 2), Expected(name: "pane")]),
        EvalCase(text: "Insalata mista, 100 g di tonno in scatola",
                 items: [Expected(name: "insalata"), Expected(name: "tonno", quantity: 100, unit: "g")]),
        EvalCase(text: "Un panino con prosciutto cotto",
                 items: [Expected(name: "panin"), Expected(name: "prosciutto")]),
        EvalCase(text: "120 grammi di fiocchi d'avena con 200 ml di latte scremato a colazione",
                 items: [Expected(name: "avena", quantity: 120, unit: "g"),
                         Expected(name: "latte", quantity: 200, unit: "ml")]),
        EvalCase(text: "Ho mangiato una porzione di lasagne",
                 items: [Expected(name: "lasagn", quantity: 1, unit: "porzione")]),
        EvalCase(text: "Due pezzi di pizza margherita",
                 items: [Expected(name: "pizza", quantity: 2, unit: "pezzo")]),
        EvalCase(text: "Un cappuccino a metà mattina",
                 items: [Expected(name: "cappuccino")]),
        EvalCase(text: "Bistecca di manzo da 180 g con patate lesse 200 g",
                 items: [Expected(name: "manzo", quantity: 180, unit: "g"),
                         Expected(name: "patat", quantity: 200, unit: "g")]),
        EvalCase(text: "Ho preso 30 g di mandorle come spuntino",
                 items: [Expected(name: "mandorl", quantity: 30, unit: "g")]),
        EvalCase(text: "Minestrone 300 ml a cena",
                 items: [Expected(name: "minestrone", quantity: 300, unit: "ml")]),
        EvalCase(text: "Un bicchiere di vino rosso",
                 items: [Expected(name: "vino")]),
        EvalCase(text: "Banana e 2 kiwi",
                 items: [Expected(name: "banan"), Expected(name: "kiwi", quantity: 2)]),
        EvalCase(text: "Ho cenato con 90 g di salmone affumicato e 60 g di pane di segale",
                 items: [Expected(name: "salmon", quantity: 90, unit: "g"),
                         Expected(name: "pane", quantity: 60, unit: "g")]),
    ]

    static let requiredPassRate = 0.8

    @Test(.enabled(if: AssistantAvailability.isAvailable,
                   "Il modello di sistema non è disponibile su questo dispositivo"))
    @MainActor
    func parsesItalianMealSentences() async throws {
        let parser = MealDraftParser()
        var passed = 0
        var failures: [String] = []

        for testCase in Self.cases {
            do {
                let draft = try await parser.parse(testCase.text)
                if Self.matches(testCase.items, draft.items) {
                    passed += 1
                } else {
                    failures.append(testCase.text)
                }
            } catch {
                failures.append("\(testCase.text) [errore: \(error.localizedDescription)]")
            }
        }

        let rate = Double(passed) / Double(Self.cases.count)
        #expect(rate >= Self.requiredPassRate,
                "Tasso di successo \(passed)/\(Self.cases.count): casi falliti \(failures)")
    }

    // MARK: - Tolerant matching

    /// Every expected item must match a distinct parsed item.
    static func matches(_ expected: [Expected], _ actual: [MealDraftItem]) -> Bool {
        var used = Set<Int>()
        for item in expected {
            guard let index = actual.indices.first(where: { i in
                !used.contains(i) && matches(item, actual[i])
            }) else { return false }
            used.insert(index)
        }
        return true
    }

    static func matches(_ expected: Expected, _ actual: MealDraftItem) -> Bool {
        guard nameMatches(expected.name, actual.name) else { return false }
        if let quantity = expected.quantity {
            guard let got = actual.quantity, abs(got - quantity) <= quantity * 0.25 else { return false }
        }
        if let unit = expected.unit {
            guard let got = actual.unit, canonicalUnit(got) == canonicalUnit(unit) else { return false }
        }
        return true
    }

    static func nameMatches(_ expected: String, _ actual: String) -> Bool {
        let a = normalize(expected)
        let b = normalize(actual)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b || a.contains(b) || b.contains(a) { return true }
        // Shared stem: "uov" matches "uova", "patat" matches "patate".
        let stem = min(a.count, b.count, 4)
        return stem >= 3 && a.prefix(stem) == b.prefix(stem)
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "it_IT"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func canonicalUnit(_ unit: String) -> String {
        switch normalize(unit) {
        case "g", "gr", "grammi", "grammo": "g"
        case "ml", "millilitri": "ml"
        case "porzione", "porzioni": "porzione"
        case "pezzo", "pezzi": "pezzo"
        default: normalize(unit)
        }
    }
}
