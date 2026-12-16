import AppIntents
import Foundation
import NutritionCore

/// Logs a library food (contracts/app-intents.md). Quantity defaults to the first serving, or 100 g.
struct LogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Registra alimento"
    static let description = IntentDescription("Registra un alimento della tua libreria nel diario di oggi.")

    @Parameter(title: "Alimento")
    var food: FoodEntity

    @Parameter(title: "Quantità")
    var quantity: Double?

    @Parameter(title: "Unità")
    var unit: IntentUnit?

    @Parameter(title: "Pasto")
    var mealSlot: IntentMealSlot?

    init() {}

    init(food: FoodEntity, quantity: Double? = nil, unit: IntentUnit? = nil, mealSlot: IntentMealSlot? = nil) {
        self.food = food
        self.quantity = quantity
        self.unit = unit
        self.mealSlot = mealSlot
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = try IntentStore.openContainer()
        let context = container.mainContext
        guard let model = try FoodLibrary.food(id: food.id, in: context) else {
            throw SvotaoIntentError.foodNotFound
        }

        let slot = mealSlot?.mealSlot ?? MealSlot.defaultSlot(minuteOfDay: minuteOfDay(.now))
        let amount: (quantity: Double, unit: QuantityUnit, label: String?)

        if let unit {
            if unit == .serving && model.servings.isEmpty {
                // No serving data for the requested unit: ask for grams (contracts/app-intents.md).
                let grams = try await $quantity.requestValue("Quantità in grammi")
                amount = (grams, .g, nil)
            } else if unit == .serving {
                let serving = model.servings.first
                amount = (quantity ?? 1, .serving, serving?.label)
            } else {
                amount = (quantity ?? 100, unit.quantityUnit, nil)
            }
        } else if let first = model.servings.first {
            amount = (quantity ?? 1, .serving, first.label)
        } else {
            amount = (quantity ?? 100, model.basis == .per100ml ? .ml : .g, nil)
        }

        let repo = DiaryRepository(context: context)
        let entry = try repo.log(
            food: model, quantity: amount.quantity, unit: amount.unit, servingLabel: amount.label,
            slot: slot, day: Day.today(), origin: .intent)
        let snapshot = try DaySnapshotBuilder.build(container: container)
        IntentStore.didWrite()

        let kcal = Int(entry.nutrientsSnapshot.kcal.rounded())
        if let left = snapshot.kcalLeft {
            return .result(dialog: "Aggiunte \(kcal) kcal di \(model.name). Ti restano \(left) kcal.")
        }
        return .result(dialog: "Aggiunte \(kcal) kcal di \(model.name).")
    }

    private func minuteOfDay(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
