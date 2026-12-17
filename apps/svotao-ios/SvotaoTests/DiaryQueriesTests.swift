import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

/// Spec 003 T018 (R4, R16): the day, week and water descriptors of `DiaryQueries`, run against an
/// in-memory store. The calendar is fixed (Europe/Rome, weeks start on Monday) so the dates are deterministic.
@Suite @MainActor
struct DiaryQueriesTests {
    /// The container is kept as a property: a context alone does not keep its container alive.
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Thursday 17 December 2026 is the selected day in these tests.
    private var thursday: Date { date(2026, 12, 17) }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func addEntry(
        on day: Date, loggedAt: Date? = nil, name: String = "Pane"
    ) throws -> DiaryEntry {
        let nutrients = Nutrients(kcal: 250, fat: 1, carbs: 50, protein: 8)
        let food = Food(name: name, nutrients: nutrients, source: .manual)
        context.insert(food)
        let entry = DiaryEntry(
            day: day, mealSlot: .lunch, food: food, quantity: 100, unit: .g,
            nutrientsSnapshot: nutrients, origin: .manual)
        if let loggedAt { entry.loggedAt = loggedAt }
        context.insert(entry)
        try context.save()
        return entry
    }

    private func fetchEntries(_ descriptor: FetchDescriptor<DiaryEntry>) throws -> [DiaryEntry] {
        try context.fetch(descriptor)
    }

    // MARK: - Day range

    @Test func dayDescriptorReturnsOnlyThatDaysEntries() throws {
        let atStart = try addEntry(on: date(2026, 12, 17), name: "Alba")
        let later = try addEntry(on: date(2026, 12, 17, hour: 12), name: "Pranzo")
        _ = try addEntry(on: date(2026, 12, 18), name: "Domani")
        _ = try addEntry(on: date(2026, 12, 16), name: "Ieri")

        let fetched = try fetchEntries(DiaryFetch.entries(on: thursday, calendar: calendar))

        #expect(Set(fetched.map(\.id)) == [atStart.id, later.id])
    }

    @Test func dayDescriptorIncludesTheDayStartAndExcludesTheNextDayStart() throws {
        let start = try addEntry(on: date(2026, 12, 17), name: "Primo")
        _ = try addEntry(on: date(2026, 12, 18), name: "Secondo")

        let fetched = try fetchEntries(DiaryFetch.entries(on: date(2026, 12, 17, hour: 15), calendar: calendar))

        #expect(fetched.map(\.id) == [start.id])
    }

    @Test func dayDescriptorSortsByLoggedAt() throws {
        let late = try addEntry(on: thursday, loggedAt: date(2026, 12, 17, hour: 20), name: "Cena")
        let early = try addEntry(on: thursday, loggedAt: date(2026, 12, 17, hour: 8), name: "Colazione")

        let fetched = try fetchEntries(DiaryFetch.entries(on: thursday, calendar: calendar))

        #expect(fetched.map(\.id) == [early.id, late.id])
    }

    // MARK: - Water

    @Test func waterDescriptorReturnsOnlyThatDaysLogs() throws {
        context.insert(WaterLog(day: thursday, ml: 250, origin: .manual))
        context.insert(WaterLog(day: date(2026, 12, 18), ml: 500, origin: .manual))
        context.insert(WaterLog(day: date(2026, 12, 16), ml: 300, origin: .manual))
        try context.save()

        let fetched = try context.fetch(DiaryFetch.water(on: thursday, calendar: calendar))

        #expect(fetched.count == 1)
        #expect(fetched.first?.ml == 250)
    }

    // MARK: - Week

    @Test func weekDescriptorMarksExactlyTheDaysWithEntries() throws {
        // Week of Monday 14 December 2026 to Sunday 20 December 2026.
        _ = try addEntry(on: date(2026, 12, 14), name: "Lunedì")
        _ = try addEntry(on: date(2026, 12, 16), name: "Mercoledì")
        _ = try addEntry(on: date(2026, 12, 16, hour: 21), name: "Mercoledì sera")
        _ = try addEntry(on: date(2026, 12, 20), name: "Domenica")
        _ = try addEntry(on: date(2026, 12, 13), name: "Domenica precedente")
        _ = try addEntry(on: date(2026, 12, 21), name: "Lunedì successivo")

        let weekStart = WeekStrip.weekStart(containing: thursday, calendar: calendar)
        let fetched = try fetchEntries(DiaryFetch.entries(inWeekStartingAt: weekStart, calendar: calendar))
        let marked = WeekStrip.markedDays(entryDays: fetched.map(\.day), calendar: calendar)

        #expect(marked == [date(2026, 12, 14), date(2026, 12, 16), date(2026, 12, 20)])
    }

    @Test func deletingTheLastEntryOfADayRemovesItFromTheWeek() throws {
        _ = try addEntry(on: date(2026, 12, 14), name: "Lunedì")
        let wednesday = try addEntry(on: date(2026, 12, 16), name: "Unico di mercoledì")

        let weekStart = WeekStrip.weekStart(containing: thursday, calendar: calendar)
        let before = WeekStrip.markedDays(
            entryDays: try fetchEntries(DiaryFetch.entries(inWeekStartingAt: weekStart, calendar: calendar)).map(\.day),
            calendar: calendar)
        #expect(before.contains(date(2026, 12, 16)))

        context.delete(wednesday)
        try context.save()

        let after = WeekStrip.markedDays(
            entryDays: try fetchEntries(DiaryFetch.entries(inWeekStartingAt: weekStart, calendar: calendar)).map(\.day),
            calendar: calendar)
        #expect(after == [date(2026, 12, 14)])
    }
}
