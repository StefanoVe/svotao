import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

/// Spec 002 T078 (research R4): library search on 3,000 foods and 20,000 diary entries
/// must stay under 50 ms median per query. Runs on the simulator with an in-memory store.
@Suite @MainActor
struct LibrarySearchPerformanceTests {
    /// The container is kept as a property: a context alone does not keep its container alive.
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private static let queries = ["", "y", "yo", "yog", "pasta", "pollo", "zz"]
    private static let runs = 5
    private static let medianLimitMs = 50.0

    private static let baseWords = [
        "Yogurt", "Pasta", "Pollo", "Manzo", "Tonno", "Salmone", "Merluzzo", "Gamberi", "Uova",
        "Latte", "Formaggio", "Ricotta", "Mozzarella", "Parmigiano", "Grana", "Burro", "Olio",
        "Pane", "Riso", "Farro", "Orzo", "Quinoa", "Ceci", "Lenticchie", "Fagioli", "Piselli",
        "Zucchine", "Melanzane", "Peperoni", "Pomodori", "Carote", "Spinaci", "Broccoli",
        "Cavolfiore", "Insalata", "Rucola", "Funghi", "Patate", "Mele", "Pere", "Banane",
        "Arance", "Kiwi", "Fragole", "Mirtilli", "Uva", "Noci", "Mandorle", "Nocciole",
        "Pistacchi", "Cioccolato", "Biscotti", "Crackers", "Miele", "Marmellata", "Cereali",
        "Avena", "Muesli", "Tofu", "Tempeh", "Prosciutto", "Bresaola", "Speck", "Salame",
    ]

    private static let variants = [
        "integrale", "al forno", "bio", "light", "con olio", "fresco", "surgelato", "in scatola",
        "a fette", "grattugiato", "intero", "scremato", "naturale", "alla griglia", "al vapore",
        "bollito", "crudo", "cotto", "secco", "essiccato", "sott'olio", "in salamoia", "affumicato",
        "stagionato", "dolce", "salato", "piccante", "speziato", "alle erbe", "all'aglio",
        "con limone", "senza sale", "senza zucchero", "proteico", "magro", "grasso", "tenero",
        "maturo", "acerbo", "giallo", "rosso", "verde", "nero", "bianco", "rosa", "mini",
        "maxi", "classico", "artigianale", "da agricoltura biologica", "di stagione", "premium",
    ]

    /// Small deterministic generator so the seeded data is the same on every run.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func seedLibrary() throws -> [Food] {
        var rng = SeededGenerator(state: 2026_12_16)
        let twoYears = 2.0 * 365 * 24 * 3600
        let now = Date.now
        var foods: [Food] = []
        foods.reserveCapacity(3_000)
        for base in Self.baseWords {
            for variant in Self.variants {
                let index = foods.count
                let nutrients = Nutrients(
                    kcal: Double(Int.random(in: 20...550, using: &rng)),
                    fat: Double(Int.random(in: 0...40, using: &rng)),
                    carbs: Double(Int.random(in: 0...80, using: &rng)),
                    protein: Double(Int.random(in: 0...35, using: &rng)))
                let food = Food(
                    name: "\(base) \(variant)", brand: index % 7 == 0 ? "Marca \(index % 40)" : nil,
                    nutrients: nutrients, source: .manual)
                food.isFavorite = index % 10 == 0
                food.lastUsedAt = now.addingTimeInterval(-Double(rng.next() % UInt64(twoYears)))
                context.insert(food)
                foods.append(food)
            }
        }

        for i in 0..<20_000 {
            let food = foods[Int(rng.next() % UInt64(foods.count))]
            let loggedAt = food.lastUsedAt ?? now
            let entry = DiaryEntry(
                day: Day.start(of: loggedAt), mealSlot: MealSlot.allCases[i % 4], food: food,
                quantity: 100, unit: .g, nutrientsSnapshot: food.nutrients, origin: .search)
            entry.loggedAt = loggedAt
            context.insert(entry)
        }
        try context.save()
        return foods
    }

    private func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1e15
    }

    @Test func searchStaysUnderMedianThresholdWithSeededLibrary() throws {
        _ = try seedLibrary()
        let repo = FoodRepository(context: context)
        let clock = ContinuousClock()

        var failures: [String] = []
        for q in Self.queries {
            // Warm-up run, not timed.
            _ = try repo.search(q, limit: 30)

            var samples: [Double] = []
            for _ in 0..<Self.runs {
                let duration = try clock.measure {
                    _ = try repo.search(q, limit: 30)
                }
                samples.append(milliseconds(duration))
            }
            let sorted = samples.sorted()
            let median = sorted[sorted.count / 2]
            let maximum = sorted.last ?? 0
            print("PERF", q, median, maximum)

            if median >= Self.medianLimitMs {
                failures.append("\(q): median \(median) ms")
            }
        }

        #expect(failures.isEmpty, "Median over \(Self.medianLimitMs) ms: \(failures.joined(separator: ", "))")
    }
}
