import AppIntents
import Foundation
import NutritionCore

/// Copies the items of one meal slot from yesterday or from the same weekday last week into today
/// (FR-016, contracts/app-intents.md). Items are logged with origin `intent`.
struct RepeatMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Ripeti un pasto"
    static let description = IntentDescription("Copia i cibi di un pasto di un giorno precedente in quello di oggi.")

    @Parameter(title: "Pasto", default: .breakfast)
    var meal: IntentMealSlot

    @Parameter(title: "Giorno di partenza", default: .yesterday)
    var fromDay: RepeatDay

    init() {}

    init(meal: IntentMealSlot, fromDay: RepeatDay) {
        self.meal = meal
        self.fromDay = fromDay
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = try IntentStore.openContainer()
        let context = container.mainContext
        let repo = DiaryRepository(context: context)
        let today = Day.today()
        let source = fromDay == .yesterday
            ? Day.adding(-1, to: today)
            : Day.adding(-7, to: today)

        let slot = meal.mealSlot
        let items = try repo.entries(on: source).filter { $0.mealSlot == slot }
        guard !items.isEmpty else {
            throw SvotaoIntentError.noMealToRepeat
        }
        for item in items {
            try repo.log(
                food: item.food, recipe: item.recipe, quantity: item.quantity, unit: item.unit,
                servingLabel: item.servingLabel, slot: slot, day: today, origin: .intent)
        }
        IntentStore.didWrite()

        let names = items.map(\.displayName).joined(separator: ", ")
        return .result(dialog: "Copiati \(items.count) alimenti: \(names).")
    }
}
