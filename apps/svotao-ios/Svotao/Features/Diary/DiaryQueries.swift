import Foundation
import NutritionCore
import SwiftData

enum DiaryFetch {
    static func entries(on day: Date, calendar: Calendar = .current) -> FetchDescriptor<DiaryEntry> {
        let start = Day.start(of: day, calendar: calendar)
        let end = Day.adding(1, to: start, calendar: calendar)
        return FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end },
            sortBy: [SortDescriptor(\.loggedAt)])
    }

    static func entries(inWeekStartingAt weekStart: Date, calendar: Calendar = .current) -> FetchDescriptor<DiaryEntry> {
        let start = Day.start(of: weekStart, calendar: calendar)
        let end = weekEnd(afterWeekStartingAt: start, calendar: calendar)
        var descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end })
        descriptor.propertiesToFetch = [\.day]
        return descriptor
    }

    static func water(on day: Date, calendar: Calendar = .current) -> FetchDescriptor<WaterLog> {
        let start = Day.start(of: day, calendar: calendar)
        let end = Day.adding(1, to: start, calendar: calendar)
        return FetchDescriptor<WaterLog>(
            predicate: #Predicate { $0.day >= start && $0.day < end })
    }

    private static func weekEnd(afterWeekStartingAt start: Date, calendar: Calendar) -> Date {
        guard let lastDay = WeekStrip.days(weekStart: start, calendar: calendar).last else { return start }
        return Day.adding(1, to: lastDay, calendar: calendar)
    }
}
