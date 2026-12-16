import Foundation
import Habits
import NutritionCore
import SwiftData

/// Maps diary entries into the habit engine's input (T056).
enum HabitInput {
    static let windowDays = 28

    /// Entries logged in the habit window, oldest first.
    @MainActor
    static func recentEntries(in context: ModelContext, now: Date = .now) throws -> [DiaryEntry] {
        let cutoff = Day.adding(-windowDays, to: Day.start(of: now))
        let descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.loggedAt >= cutoff },
            sortBy: [SortDescriptor(\.loggedAt)])
        return try context.fetch(descriptor)
    }

    /// Food id, or recipe id, as a string. Entries have exactly one of the two.
    static func key(for entry: DiaryEntry) -> String? {
        (entry.food?.id ?? entry.recipe?.id)?.uuidString
    }

    static func loggedItems(_ entries: [DiaryEntry]) -> [LoggedItem] {
        entries.compactMap { entry in
            guard let key = key(for: entry) else { return nil }
            return LoggedItem(key: key, mealSlot: entry.mealSlot, loggedAt: entry.loggedAt)
        }
    }
}

/// Rebuilds the `HabitPatternRecord` cache (data-model.md `HabitPattern`: derived, never exported).
enum HabitCache {
    /// Delete all, then insert the current patterns.
    @MainActor
    static func rebuild(context: ModelContext, now: Date = .now) throws {
        let entries = try HabitInput.recentEntries(in: context, now: now)
        let patterns = HabitEngine.patterns(
            from: HabitInput.loggedItems(entries), now: now, calendar: .current,
            windowDays: HabitInput.windowDays)
        for old in try context.fetch(FetchDescriptor<HabitPatternRecord>()) {
            context.delete(old)
        }
        for pattern in patterns {
            context.insert(HabitPatternRecord(
                key: pattern.key, mealSlot: pattern.mealSlot.rawValue,
                weekdayType: pattern.weekdayType.rawValue,
                medianMinuteOfDay: pattern.medianMinuteOfDay, score: pattern.score,
                lastSeen: pattern.lastSeen))
        }
        try context.save()
    }
}

/// Launch-time wiring: rebuilds the habit cache now and after every diary change.
/// Must be called once from `SvotaoApp.init` (see the report of T056).
@MainActor
enum SuggestionsBootstrap {
    private static var started = false

    static func start(container: ModelContainer) {
        guard !started else { return }
        started = true
        func rebuild() { try? HabitCache.rebuild(context: container.mainContext) }
        rebuild()
        DiaryEvents.entryChanged.append { _, _ in rebuild() }
        DiaryEvents.entryDeleted.append { _ in rebuild() }
    }
}
