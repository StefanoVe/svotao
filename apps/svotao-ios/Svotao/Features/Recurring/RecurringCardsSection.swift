import Foundation
import NutritionCore
import SwiftData
import SwiftUI

/// Weekday bitmask helpers (data-model.md `RecurringMeal.weekdays`: bit 0 = Monday … bit 6 = Sunday).
enum RecurringWeekdays {
    static let names = ["Lunedì", "Martedì", "Mercoledì", "Giovedì", "Venerdì", "Sabato", "Domenica"]

    /// Bit index for the weekday of `date`. Calendar weekday 1 is Sunday, 2 is Monday.
    static func bit(for date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func summary(_ mask: Int) -> String {
        let selected = names.indices.filter { mask & (1 << $0) != 0 }.map { names[$0] }
        return selected.isEmpty ? "Nessun giorno" : selected.joined(separator: ", ")
    }
}

/// Resolution of recurring items against the library (items store ids, not relationships).
enum RecurringLogging {
    @MainActor
    static func resolve(_ item: RecurringItem, in context: ModelContext) -> (food: Food?, recipe: Recipe?) {
        if let foodId = item.foodId {
            var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.id == foodId })
            descriptor.fetchLimit = 1
            if let food = try? context.fetch(descriptor).first { return (food, nil) }
        }
        if let recipeId = item.recipeId {
            var descriptor = FetchDescriptor<Recipe>(predicate: #Predicate { $0.id == recipeId })
            descriptor.fetchLimit = 1
            if let recipe = try? context.fetch(descriptor).first { return (nil, recipe) }
        }
        return (nil, nil)
    }

    @MainActor
    static func name(for item: RecurringItem, in context: ModelContext) -> String? {
        let resolved = resolve(item, in: context)
        return resolved.food?.name ?? resolved.recipe?.name
    }
}

/// "Da confermare" cards for the active recurring meals of `day` (T058, FR-019).
/// Nothing is logged automatically: "Conferma" logs the items, "Salta" only marks the day.
struct RecurringCardsSection: View {
    let day: Date
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<RecurringMeal> { $0.isActive }, sort: \RecurringMeal.name)
    private var meals: [RecurringMeal]
    @State private var error: String?

    /// Meals scheduled on this weekday and not yet confirmed or skipped for this day.
    private var due: [RecurringMeal] {
        let start = Day.start(of: day)
        let bit = RecurringWeekdays.bit(for: start)
        return meals.filter { meal in
            guard meal.weekdays & (1 << bit) != 0 else { return false }
            guard let last = meal.lastConfirmedDay else { return true }
            return start > Day.start(of: last)
        }
    }

    var body: some View {
        let due = due
        if !due.isEmpty {
            Section {
                ForEach(due) { meal in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(meal.name).font(.headline)
                            Spacer()
                            Text(meal.mealSlot.localizedName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(itemsSummary(meal))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button("Conferma") { confirm(meal) }
                                .buttonStyle(.borderedProminent)
                            Button("Salta") { skip(meal) }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Da confermare")
            } footer: {
                if let error { Text(error).foregroundStyle(.red) }
            }
        }
    }

    private func itemsSummary(_ meal: RecurringMeal) -> String {
        let names = meal.items.compactMap { RecurringLogging.name(for: $0, in: context) }
        return names.isEmpty ? "Nessun alimento" : names.joined(separator: ", ")
    }

    private func confirm(_ meal: RecurringMeal) {
        let start = Day.start(of: day)
        let repo = DiaryRepository(context: context)
        var missing = 0
        for item in meal.items {
            let resolved = RecurringLogging.resolve(item, in: context)
            guard resolved.food != nil || resolved.recipe != nil else {
                missing += 1
                continue
            }
            do {
                try repo.log(
                    food: resolved.food, recipe: resolved.recipe, quantity: item.quantity,
                    unit: item.unit, servingLabel: item.servingLabel, slot: meal.mealSlot,
                    day: start, origin: .recurring)
            } catch {
                missing += 1
            }
        }
        markConfirmed(meal, on: start)
        error = missing > 0 ? "\(missing) voci non registrate: alimento non più disponibile." : nil
    }

    private func skip(_ meal: RecurringMeal) {
        markConfirmed(meal, on: Day.start(of: day))
        error = nil
    }

    private func markConfirmed(_ meal: RecurringMeal, on start: Date) {
        meal.lastConfirmedDay = start
        meal.updatedAt = .now
        do {
            try context.save()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
