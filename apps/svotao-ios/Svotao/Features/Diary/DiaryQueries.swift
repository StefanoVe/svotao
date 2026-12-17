import Foundation
import NutritionCore
import SwiftData

/// Fetch descriptors for the Diary's day and week reads (R4). They are read-only and bounded to the requested
/// range, so no Diary screen loads the whole history. The day boundaries come from the calendar passed in
/// (`Day.start(of:calendar:)`, DST-safe). The predicates live here so the app tests can run them on an in-memory store.
enum DiaryFetch {
    /// Entries whose `day` is in `[start, start + 1 day)`, sorted by `loggedAt` (data-model.md `DiaryEntry.day`).
    static func entries(on day: Date, calendar: Calendar = .current) -> FetchDescriptor<DiaryEntry> {
        let start = Day.start(of: day, calendar: calendar)
        let end = Day.adding(1, to: start, calendar: calendar)
        return FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end },
            sortBy: [SortDescriptor(\.loggedAt)])
    }

    /// Entries in `[weekStart, weekStart + 7 days)` for the week strip markers. Only `day` is fetched.
    /// `WeekStrip.markedDays` turns the result into the marked days.
    static func entries(inWeekStartingAt weekStart: Date, calendar: Calendar = .current) -> FetchDescriptor<DiaryEntry> {
        let start = Day.start(of: weekStart, calendar: calendar)
        let end = weekEnd(afterWeekStartingAt: start, calendar: calendar)
        var descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end })
        descriptor.propertiesToFetch = [\.day]
        return descriptor
    }

    /// Water logs whose `day` is the given local day.
    static func water(on day: Date, calendar: Calendar = .current) -> FetchDescriptor<WaterLog> {
        let start = Day.start(of: day, calendar: calendar)
        let end = Day.adding(1, to: start, calendar: calendar)
        return FetchDescriptor<WaterLog>(
            predicate: #Predicate { $0.day >= start && $0.day < end })
    }

    /// Start of the day after the seventh day of the week, built from `WeekStrip.days` (DST-safe).
    private static func weekEnd(afterWeekStartingAt start: Date, calendar: Calendar) -> Date {
        guard let lastDay = WeekStrip.days(weekStart: start, calendar: calendar).last else { return start }
        return Day.adding(1, to: lastDay, calendar: calendar)
    }
}
