import Foundation
import Habits
import NutritionCore
import SwiftData

struct DaySnapshot: Sendable {
    let summary: DaySummary
    let hasProfile: Bool
    let waterEnabled: Bool
    let suggestions: [SuggestedFood]

    var kcalEaten: Double { summary.totals.kcal }

    var kcalTarget: Int? {
        summary.budgetKcal.map { Int($0.rounded()) }
    }

    var protein: Double { summary.totals.protein }
    var carbs: Double { summary.totals.carbs }
    var fat: Double { summary.totals.fat }

    var proteinTarget: Int? { summary.protein.target.map { Int($0.rounded()) } }
    var carbsTarget: Int? { summary.carbs.target.map { Int($0.rounded()) } }
    var fatTarget: Int? { summary.fat.target.map { Int($0.rounded()) } }

    var waterMl: Int { summary.waterMl }
    var waterTargetMl: Int { summary.waterTargetMl }

    var kcalLeft: Int? {
        kcalTarget.map { $0 - Int(kcalEaten.rounded()) }
    }
}

struct SuggestedFood: Sendable, Identifiable {
    let id: UUID
    let name: String
}

@MainActor
enum DaySnapshotBuilder {
    static let historyDays = 28
    static let defaultWaterTargetMl = 2000

    static func build(
        container: ModelContainer, now: Date = .now, suggestionLimit: Int = 2,
        activeEnergy: ActiveEnergyReading? = ActiveEnergyStore.read()
    ) throws -> DaySnapshot {
        let context = container.mainContext
        let calendar = Calendar.current
        let diary = DiaryRepository(context: context)
        let profile = try TargetRepository(context: context).profile()
        let target = try TargetRepository(context: context).current(on: now)
        let entries = try diary.entries(on: now)
        let waterMl = try diary.totals(on: now).waterMl

        let counted = profile.map { $0.useActiveEnergy && $0.healthKitEnabled } ?? false
        let activeKcal = counted ? (activeEnergy?.kcal(on: now, calendar: calendar) ?? 0) : 0

        let summary = DaySummary.make(
            day: now,
            snapshots: entries.map(\.nutrientsSnapshot),
            target: target?.targetValues,
            activeEnergyKcal: activeKcal,
            waterMl: waterMl,
            calendar: calendar)

        return DaySnapshot(
            summary: summary,
            hasProfile: profile != nil,
            waterEnabled: IntentStore.waterTrackerEnabled,
            suggestions: try suggestions(in: context, now: now, calendar: calendar, limit: suggestionLimit))
    }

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
