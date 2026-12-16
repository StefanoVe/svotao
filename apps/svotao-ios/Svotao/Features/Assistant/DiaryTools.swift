import Foundation
import FoundationModels
import NutritionCore
import SwiftData

// Tools for the diary Q&A session (research R6, FR-020). Every number in an answer comes from
// these tools: the instructions tell the model to call them and never to estimate.

@Generable(description: "Intervallo di giorni da considerare, che termina oggi.")
struct DiaryRangeArguments {
    @Guide(description: "Numero di giorni, da 1 a 366. Per 'questa settimana' usa 7, per 'questo mese' usa 30.")
    var days: Int
}

@Generable(description: "Intervallo di giorni e nutriente da totalizzare.")
struct DiaryTotalsArguments {
    @Guide(description: "Numero di giorni, da 1 a 366, che termina oggi.")
    var days: Int

    @Guide(description: "Nutriente: kcal, proteine, carboidrati, grassi o fibre.")
    var nutrient: String
}

/// The nutrients the diary can total.
enum DiaryNutrient: String, CaseIterable {
    case kcal, proteine, carboidrati, grassi, fibre

    init?(modelText: String) {
        let t = modelText.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                  locale: Locale(identifier: "it_IT"))
        switch t {
        case "kcal", "calorie", "energia": self = .kcal
        case "proteine", "proteina", "protein": self = .proteine
        case "carboidrati", "carboidrato", "carbs", "carb": self = .carboidrati
        case "grassi", "grasso", "fat", "lipidi": self = .grassi
        case "fibre", "fibra", "fiber", "fibres": self = .fibre
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .kcal: "energia"
        case .proteine: "proteine"
        case .carboidrati: "carboidrati"
        case .grassi: "grassi"
        case .fibre: "fibre"
        }
    }

    var unit: String { self == .kcal ? "kcal" : "g" }

    func value(in n: Nutrients) -> Double {
        switch self {
        case .kcal: n.kcal
        case .proteine: n.protein
        case .carboidrati: n.carbs
        case .grassi: n.fat
        case .fibre: n.fiber ?? 0
        }
    }

    /// Daily target from the current TargetSet, when the app has one for this nutrient.
    func target(in t: TargetSet) -> Int? {
        switch self {
        case .kcal: t.kcal
        case .proteine: t.proteinG
        case .carboidrati: t.carbsG
        case .grassi: t.fatG
        case .fibre: nil
        }
    }
}

/// Local queries behind the tools. They run on the main actor with a `ModelContext` built from
/// the shared container (`PersistenceController.makeShared()`).
@MainActor
enum DiaryQueries {
    static func window(days: Int) -> (start: Date, end: Date, days: Int) {
        let n = min(max(days, 1), 366)
        let today = Day.today()
        return (Day.adding(-(n - 1), to: today), Day.adding(1, to: today), n)
    }

    static func totals(container: ModelContainer, days: Int, nutrient: String) throws -> String {
        guard let nutrient = DiaryNutrient(modelText: nutrient) else {
            return "Nutriente non riconosciuto. Usa kcal, proteine, carboidrati, grassi o fibre."
        }
        let context = ModelContext(container)
        let (start, end, n) = window(days: days)
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end }))
        let total = entries.reduce(0) { $0 + nutrient.value(in: $1.nutrientsSnapshot) }
        let loggedDays = Set(entries.map(\.day)).count
        var text = "Totale \(nutrient.label) negli ultimi \(n) giorni: \(format(total)) \(nutrient.unit). "
            + "Voci nel diario: \(entries.count), giorni con voci: \(loggedDays)."
        if loggedDays > 0 {
            text += " Media per giorno con voci: \(format(total / Double(loggedDays))) \(nutrient.unit)."
        }
        if let target = try TargetRepository(context: context).current(),
           let goal = nutrient.target(in: target) {
            text += " Obiettivo giornaliero attuale: \(goal) \(nutrient.unit)."
        }
        return text
    }

    static func weightTrend(container: ModelContainer, days: Int) throws -> String {
        let context = ModelContext(container)
        let (start, end, n) = window(days: days)
        let logs = try context.fetch(FetchDescriptor<WeightLog>(
            predicate: #Predicate { $0.day >= start && $0.day < end },
            sortBy: [SortDescriptor(\.measuredAt)]))
        guard let first = logs.first, let last = logs.last, logs.count >= 2 else {
            return "Dati insufficienti: servono almeno due pesate negli ultimi \(n) giorni (ne ho trovate \(logs.count))."
        }
        let delta = last.kg - first.kg
        let spanDays = max(Calendar.current.dateComponents([.day], from: first.day, to: last.day).day ?? 1, 1)
        let perWeek = delta / Double(spanDays) * 7
        let from = first.day.formatted(.dateTime.day().month(.twoDigits))
        let to = last.day.formatted(.dateTime.day().month(.twoDigits))
        return "Peso negli ultimi \(n) giorni: da \(format(first.kg)) kg (\(from)) a \(format(last.kg)) kg (\(to)). "
            + "Variazione \(format(delta)) kg, cioè \(format(perWeek)) kg a settimana. Pesate: \(logs.count)."
    }

    static func topFoods(container: ModelContainer, days: Int) throws -> String {
        let context = ModelContext(container)
        let (start, end, n) = window(days: days)
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end }))
        guard !entries.isEmpty else { return "Nessuna voce nel diario negli ultimi \(n) giorni." }
        let grouped = Dictionary(grouping: entries) { $0.displayName }
        let ranked = grouped
            .map { (name: $0.key, count: $0.value.count, kcal: $0.value.reduce(0) { $0 + $1.nutrientsSnapshot.kcal }) }
            .sorted { ($0.count, $0.kcal) > ($1.count, $1.kcal) }
            .prefix(5)
        let lines = ranked.enumerated().map { i, r in
            "\(i + 1). \(r.name): \(r.count) volte, \(format(r.kcal)) kcal in totale"
        }
        return "Alimenti più registrati negli ultimi \(n) giorni:\n" + lines.joined(separator: "\n")
    }

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "it_IT")))
    }
}

struct DiaryTotalsTool: Tool {
    typealias Arguments = DiaryTotalsArguments
    typealias Output = String

    let name = "diaryTotals"
    let description = "Totale di un nutriente (energia, proteine, carboidrati, grassi, fibre) nel diario per un numero di giorni che termina oggi."
    let container: ModelContainer

    @concurrent func call(arguments: DiaryTotalsArguments) async throws -> String {
        let container = self.container
        return try await DiaryQueries.totals(
            container: container, days: arguments.days, nutrient: arguments.nutrient)
    }
}

struct WeightTrendTool: Tool {
    typealias Arguments = DiaryRangeArguments
    typealias Output = String

    let name = "weightTrend"
    let description = "Andamento del peso (pesate, variazione e variazione a settimana) per un numero di giorni che termina oggi."
    let container: ModelContainer

    @concurrent func call(arguments: DiaryRangeArguments) async throws -> String {
        let container = self.container
        return try await DiaryQueries.weightTrend(container: container, days: arguments.days)
    }
}

struct TopFoodsTool: Tool {
    typealias Arguments = DiaryRangeArguments
    typealias Output = String

    let name = "topFoods"
    let description = "Gli alimenti più registrati nel diario, con numero di volte e kcal, per un numero di giorni che termina oggi."
    let container: ModelContainer

    @concurrent func call(arguments: DiaryRangeArguments) async throws -> String {
        let container = self.container
        return try await DiaryQueries.topFoods(container: container, days: arguments.days)
    }
}

enum DiaryTools {
    /// The three diary tools over one shared container.
    static func all(container: ModelContainer) -> [any Tool] {
        [
            DiaryTotalsTool(container: container),
            WeightTrendTool(container: container),
            TopFoodsTool(container: container),
        ]
    }
}
