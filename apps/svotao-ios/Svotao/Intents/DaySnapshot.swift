import Foundation
import Habits
import NutritionCore
import SwiftData

/// Today's numbers for the summary intent and the widgets. Built from the shared store only.
struct DaySnapshot: Sendable {
    var kcalEaten: Double
    var kcalTarget: Int?
    var protein: Double
    var carbs: Double
    var fat: Double
    var proteinTarget: Int?
    var carbsTarget: Int?
    var fatTarget: Int?
    var waterMl: Int
    var waterTargetMl: Int
    /// Water tracker device setting. When off, the water figures are not shown in summaries or widgets.
    var waterEnabled: Bool
    var suggestions: [SuggestedFood]

    /// kcal still available today, nil without a target (data-model.md `TargetSet.kcal`).
    var kcalLeft: Int? {
        kcalTarget.map { $0 - Int(kcalEaten.rounded()) }
    }
}

/// A food suggested for the current meal slot by `HabitEngine` (FR-015).
struct SuggestedFood: Sendable, Identifiable {
    let id: UUID
    let name: String
}

@MainActor
enum DaySnapshotBuilder {
    static let historyDays = 28
    static let defaultWaterTargetMl = 2000

    static func build(container: ModelContainer, now: Date = .now, suggestionLimit: Int = 2) throws -> DaySnapshot {
        let context = container.mainContext
        let calendar = Calendar.current
        let totals = try DiaryRepository(context: context).totals(on: now)
        let target = try TargetRepository(context: context).current(on: now)

        return DaySnapshot(
            kcalEaten: totals.eaten.kcal,
            kcalTarget: target?.kcal,
            protein: totals.eaten.protein,
            carbs: totals.eaten.carbs,
            fat: totals.eaten.fat,
            proteinTarget: target?.proteinG,
            carbsTarget: target?.carbsG,
            fatTarget: target?.fatG,
            waterMl: totals.waterMl,
            waterTargetMl: target?.waterMl ?? defaultWaterTargetMl,
            waterEnabled: IntentStore.waterTrackerEnabled,
            suggestions: try suggestions(in: context, now: now, calendar: calendar, limit: suggestionLimit))
    }

    /// Top foods for the current slot. Only foods from the library are suggested, never recipes,
    /// because `LogFoodIntent` logs foods.
    private static func suggestions(
        in context: ModelContext, now: Date, calendar: Calendar, limit: Int
    ) throws -> [SuggestedFood] {
        let since = calendar.date(byAdding: .day, value: -historyDays, to: calendar.startOfDay(for: now)) ?? now
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.loggedAt >= since }))
        let items = entries.compactMap { entry -> LoggedItem? in
            guard let food = entry.food else { return nil }
            return LoggedItem(key: food.id.uuidString, mealSlot: entry.mealSlot, loggedAt: entry.loggedAt)
        }
        let patterns = HabitEngine.patterns(from: items, now: now, calendar: calendar, windowDays: historyDays)
        let ranked = HabitEngine.suggestions(patterns: patterns, now: now, calendar: calendar, limit: 5)

        let foods = try context.fetch(FetchDescriptor<Food>(predicate: #Predicate { !$0.isArchived }))
        var byId: [String: Food] = [:]
        for food in foods { byId[food.id.uuidString] = food }
        return ranked.compactMap { pattern -> SuggestedFood? in
            guard let food = byId[pattern.key] else { return nil }
            return SuggestedFood(id: food.id, name: food.name)
        }
        .prefix(limit)
        .map { $0 }
    }
}
