#if DEBUG
import Foundation
import NutritionCore
import SwiftData

/// DEBUG-only diary seed for UI tests and manual checks (launch arguments `-uiTesting -uiTestingDiarySeed`,
/// see quickstart.md › Launch arguments). Runs after `SvotaoApp.seedUITestProfile`, which provides the
/// profile (female, 30 years, 170 cm, 65 kg, moderate, maintain), the weight and the computed `TargetSet`:
/// kcal 2172, protein 78 g, carbs 303 g, fat 72 g, water 2000 ml. The saved food "Yogurt greco 0%" is reused.
///
/// The seeded `TargetSet` (from `seedUITestProfile`) is backdated to 30 days before today, so every seeded day uses
/// the same target, 2172 kcal, and past days do not read "mangiate" (no target). Its `effectiveFrom` is unique, so
/// only the one `TargetSet` is changed.
///
/// Seeded values, days as offsets from today (local calendar day):
/// - **today (0): 30 entries**, `loggedAt` increasing, all `origin: manual`.
///   - breakfast 6 entries, lunch 10 entries (5 distinct foods: chicken, rice, lentils, oil, tomato),
///     dinner 9 entries, snack 5 entries.
///   - totals: **kcal 2150, protein 74 g (under the 78 g target), carbs 305 g, fat 76 g (over the 72 g target)**,
///     fibre 35.3 g (stated), sugars 63.2 g (stated), salt 0.1 g (stated).
///   - **water 500 ml** (two `WaterLog` entries of 250 ml).
/// - **−1: 2 entries**: oats 50 g (breakfast), banana 100 g (snack). Fibre is stated: 7.9 g.
///   Totals: kcal 284, protein 9.5 g, carbs 56 g, fat 3.8 g.
/// - **−3: 3 entries**: yogurt 150 g (breakfast), chicken 150 g (lunch), rice 200 g (dinner).
///   No entry states fibre. Totals: kcal 596, protein 67 g, carbs 61 g, fat 6.6 g.
/// - **−5: 2 entries**: rice 150 g (lunch), yogurt 125 g (snack). No entry states fibre.
///   Totals: kcal 269, protein 16.6 g, carbs 46.5 g, fat 0.95 g.
/// - No other day has entries (days −2, −4, −6 and the earlier days are empty; day −7 is empty too).
///   Water is logged only today.
///
/// With `-uiTestingNoTargets` as well, every `TargetSet` is deleted after seeding, so the Diary shows a day without
/// targets: the goal card has no budget and the macro tiles show grams eaten (contract § Goal card, § Macro tiles).
@MainActor
func seedDiaryUITestData(context: ModelContext) {
    let existing = (try? context.fetch(FetchDescriptor<Food>())) ?? []
    var foods: [String: Food] = [:]
    for spec in diarySeedFoodSpecs {
        if let saved = existing.first(where: { $0.name == spec.name }) {
            foods[spec.key] = saved
        } else {
            let food = Food(name: spec.name, nutrients: spec.nutrients, source: .manual)
            context.insert(food)
            foods[spec.key] = food
        }
    }

    let today = Day.today()
    // The profile seed's TargetSet is effective from today. Backdate it so past seeded days share the same target.
    if let target = (try? context.fetch(FetchDescriptor<TargetSet>()))?.first {
        target.effectiveFrom = Day.adding(-30, to: today)
    }
    for (offset, lines) in diarySeedDays {
        let dayStart = Day.adding(offset, to: today)
        for (index, line) in lines.enumerated() {
            guard let food = foods[line.food] else { continue }
            let entry = DiaryEntry(
                day: dayStart, mealSlot: line.slot, food: food, quantity: line.grams, unit: .g,
                nutrientsSnapshot: food.nutrients.forAmount(line.grams), origin: .manual)
            // Increasing times, 07:00 onwards, twenty minutes apart.
            entry.loggedAt = Calendar.current.date(
                byAdding: .minute, value: 7 * 60 + index * 20, to: dayStart) ?? dayStart
            context.insert(entry)
        }
    }

    context.insert(WaterLog(day: today, ml: 250, origin: .manual))
    context.insert(WaterLog(day: today, ml: 250, origin: .manual))

    // `-uiTestingNoTargets`: a day without targets. Remove every TargetSet, so no budget or target is in force.
    if ProcessInfo.processInfo.arguments.contains("-uiTestingNoTargets") {
        for target in (try? context.fetch(FetchDescriptor<TargetSet>())) ?? [] {
            context.delete(target)
        }
    }
    try? context.save()
}

/// One line of a seeded day: the meal, the food key from `diarySeedFoodSpecs`, and grams.
private struct DiarySeedLine {
    let slot: MealSlot
    let food: String
    let grams: Double

    init(_ slot: MealSlot, _ food: String, _ grams: Double) {
        self.slot = slot
        self.food = food
        self.grams = grams
    }
}

private struct DiarySeedFood {
    let key: String
    let name: String
    let nutrients: Nutrients
}

/// Per 100 g. Fibre is set for oats, lentils, tomato and banana only. Sugars are set for oats, lentils,
/// tomato and banana. Salt is set for chicken, oats, lentils and tomato. Rice, oil and yogurt have none.
private let diarySeedFoodSpecs: [DiarySeedFood] = [
    DiarySeedFood(key: "chicken", name: "Petto di pollo", nutrients: Nutrients(
        kcal: 165, fat: 3.6, carbs: 0, protein: 31, salt: 0.1)),
    DiarySeedFood(key: "rice", name: "Riso cotto", nutrients: Nutrients(
        kcal: 130, fat: 0.3, carbs: 28, protein: 2.7)),
    DiarySeedFood(key: "lentils", name: "Lenticchie cotte", nutrients: Nutrients(
        kcal: 116, fat: 0.4, carbs: 20, sugars: 1.8, fiber: 7.9, protein: 9, salt: 0.01)),
    DiarySeedFood(key: "oil", name: "Olio d'oliva", nutrients: Nutrients(
        kcal: 884, fat: 100, carbs: 0, protein: 0)),
    DiarySeedFood(key: "tomato", name: "Pomodoro", nutrients: Nutrients(
        kcal: 18, fat: 0.2, carbs: 3.9, sugars: 2.6, fiber: 1.2, protein: 0.9, salt: 0.01)),
    DiarySeedFood(key: "oats", name: "Fiocchi d'avena", nutrients: Nutrients(
        kcal: 389, fat: 6.9, carbs: 66, sugars: 1, fiber: 10.6, protein: 16.9, salt: 0.01)),
    DiarySeedFood(key: "banana", name: "Banana", nutrients: Nutrients(
        kcal: 89, fat: 0.3, carbs: 23, sugars: 12.2, fiber: 2.6, protein: 1.1)),
    DiarySeedFood(key: "yogurt", name: "Yogurt greco 0%", nutrients: Nutrients(
        kcal: 59, fat: 0.4, carbs: 3.6, protein: 10)),
]

/// Day offset (0 = today) and its lines in logging order.
private let diarySeedDays: [(Int, [DiarySeedLine])] = [
    (0, [
        DiarySeedLine(.breakfast, "oats", 40),
        DiarySeedLine(.breakfast, "banana", 80),
        DiarySeedLine(.breakfast, "yogurt", 50),
        DiarySeedLine(.breakfast, "oats", 30),
        DiarySeedLine(.breakfast, "banana", 80),
        DiarySeedLine(.breakfast, "oil", 10),
        DiarySeedLine(.lunch, "chicken", 30),
        DiarySeedLine(.lunch, "rice", 150),
        DiarySeedLine(.lunch, "lentils", 40),
        DiarySeedLine(.lunch, "oil", 12),
        DiarySeedLine(.lunch, "tomato", 100),
        DiarySeedLine(.lunch, "chicken", 10),
        DiarySeedLine(.lunch, "rice", 100),
        DiarySeedLine(.lunch, "lentils", 30),
        DiarySeedLine(.lunch, "oil", 20),
        DiarySeedLine(.lunch, "tomato", 80),
        DiarySeedLine(.dinner, "chicken", 30),
        DiarySeedLine(.dinner, "rice", 100),
        DiarySeedLine(.dinner, "lentils", 40),
        DiarySeedLine(.dinner, "tomato", 60),
        DiarySeedLine(.dinner, "oil", 10),
        DiarySeedLine(.dinner, "yogurt", 20),
        DiarySeedLine(.dinner, "oats", 20),
        DiarySeedLine(.dinner, "banana", 60),
        DiarySeedLine(.dinner, "oil", 5),
        DiarySeedLine(.snack, "banana", 120),
        DiarySeedLine(.snack, "tomato", 100),
        DiarySeedLine(.snack, "oats", 20),
        DiarySeedLine(.snack, "oil", 5),
        DiarySeedLine(.snack, "banana", 80),
    ]),
    (-1, [
        DiarySeedLine(.breakfast, "oats", 50),
        DiarySeedLine(.snack, "banana", 100),
    ]),
    (-3, [
        DiarySeedLine(.breakfast, "yogurt", 150),
        DiarySeedLine(.lunch, "chicken", 150),
        DiarySeedLine(.dinner, "rice", 200),
    ]),
    (-5, [
        DiarySeedLine(.lunch, "rice", 150),
        DiarySeedLine(.snack, "yogurt", 125),
    ]),
]
#endif
