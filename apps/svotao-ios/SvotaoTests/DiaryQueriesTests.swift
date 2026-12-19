import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct DiaryEntrySpec: Sendable {
    let name: String
    let day: Int
    let hour: Int
    let loggedHour: Int?

    init(_ name: String, day: Int, hour: Int = 0, loggedHour: Int? = nil) {
        self.name = name
        self.day = day
        self.hour = hour
        self.loggedHour = loggedHour
    }
}

struct DiaryDayCase: CustomTestStringConvertible, Sendable {
    let label: String
    let entries: [DiaryEntrySpec]
    let queryDay: Int
    let queryHour: Int
    let expectedNames: [String]

    var testDescription: String { label }
}

struct WeekMarkCase: CustomTestStringConvertible, Sendable {
    let label: String
    let entries: [DiaryEntrySpec]
    let expectedMarked: [Int]
    let deletesDay: Int?
    let expectedAfterDelete: [Int]

    var testDescription: String { label }
}

private let dayCases: [DiaryDayCase] = [
    DiaryDayCase(
        label: "a day returns only its own entries",
        entries: [
            DiaryEntrySpec("Alba", day: 17), DiaryEntrySpec("Pranzo", day: 17, hour: 12),
            DiaryEntrySpec("Domani", day: 18), DiaryEntrySpec("Ieri", day: 16),
        ],
        queryDay: 17, queryHour: 0, expectedNames: ["Alba", "Pranzo"]),
    DiaryDayCase(
        label: "the day starts at midnight and the next day is excluded",
        entries: [DiaryEntrySpec("Primo", day: 17), DiaryEntrySpec("Secondo", day: 18)],
        queryDay: 17, queryHour: 15, expectedNames: ["Primo"]),
    DiaryDayCase(
        label: "entries sort by the time they were logged",
        entries: [
            DiaryEntrySpec("Cena", day: 17, loggedHour: 20),
            DiaryEntrySpec("Colazione", day: 17, loggedHour: 8),
        ],
        queryDay: 17, queryHour: 0, expectedNames: ["Colazione", "Cena"]),
]

private let weekCases: [WeekMarkCase] = [
    WeekMarkCase(
        label: "marks exactly the days with entries",
        entries: [
            DiaryEntrySpec("Lunedì", day: 14), DiaryEntrySpec("Mercoledì", day: 16),
            DiaryEntrySpec("Mercoledì sera", day: 16, hour: 21), DiaryEntrySpec("Domenica", day: 20),
            DiaryEntrySpec("Domenica precedente", day: 13), DiaryEntrySpec("Lunedì successivo", day: 21),
        ],
        expectedMarked: [14, 16, 20], deletesDay: nil, expectedAfterDelete: []),
    WeekMarkCase(
        label: "deleting the last entry of a day removes it from the week",
        entries: [DiaryEntrySpec("Lunedì", day: 14), DiaryEntrySpec("Unico di mercoledì", day: 16)],
        expectedMarked: [14, 16], deletesDay: 16, expectedAfterDelete: [14]),
]

@Suite @MainActor
struct DiaryQueriesTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private var thursday: Date { date(2026, 12, 17) }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func decemberDate(_ day: Int, hour: Int = 0) -> Date {
        date(2026, 12, day, hour: hour)
    }

    private func addEntry(_ spec: DiaryEntrySpec) throws {
        let nutrients = Nutrients(kcal: 250, fat: 1, carbs: 50, protein: 8)
        let food = Food(name: spec.name, nutrients: nutrients, source: .manual)
        context.insert(food)
        let entryDay = decemberDate(spec.day, hour: spec.hour)
        let entry = DiaryEntry(
            day: entryDay, mealSlot: .lunch, food: food, quantity: 100, unit: .g,
            nutrientsSnapshot: nutrients, origin: .manual)
        entry.loggedAt = spec.loggedHour.map { decemberDate(spec.day, hour: $0) } ?? entryDay
        context.insert(entry)
        try context.save()
    }

    private func fetchEntries(_ descriptor: FetchDescriptor<DiaryEntry>) throws -> [DiaryEntry] {
        try context.fetch(descriptor)
    }

    @Test(arguments: dayCases)
    func dayDescriptorReturnsTheDaysEntriesInLoggedOrder(_ scenario: DiaryDayCase) throws {
        for spec in scenario.entries {
            try addEntry(spec)
        }

        let fetched = try fetchEntries(
            DiaryFetch.entries(on: decemberDate(scenario.queryDay, hour: scenario.queryHour), calendar: calendar))

        #expect(fetched.compactMap { $0.food?.name } == scenario.expectedNames)
    }

    @Test func waterDescriptorReturnsOnlyThatDaysLogs() throws {
        context.insert(WaterLog(day: thursday, ml: 250, origin: .manual))
        context.insert(WaterLog(day: date(2026, 12, 18), ml: 500, origin: .manual))
        context.insert(WaterLog(day: date(2026, 12, 16), ml: 300, origin: .manual))
        try context.save()

        let fetched = try context.fetch(DiaryFetch.water(on: thursday, calendar: calendar))

        #expect(fetched.count == 1)
        #expect(fetched.first?.ml == 250)
    }

    @Test(arguments: weekCases)
    func weekDescriptorMarksOnlyDaysWithEntriesAndUnmarksDeletedOnes(_ scenario: WeekMarkCase) throws {
        for spec in scenario.entries {
            try addEntry(spec)
        }
        #expect(try markedWeekDays() == Set(scenario.expectedMarked.map { decemberDate($0) }))

        guard let deletedDay = scenario.deletesDay else { return }
        let deleted = try #require(
            try fetchEntries(DiaryFetch.entries(on: decemberDate(deletedDay), calendar: calendar)).first)
        context.delete(deleted)
        try context.save()

        #expect(try markedWeekDays() == Set(scenario.expectedAfterDelete.map { decemberDate($0) }))
    }

    private func markedWeekDays() throws -> Set<Date> {
        let weekStart = WeekStrip.weekStart(containing: thursday, calendar: calendar)
        let weekEntries = try fetchEntries(DiaryFetch.entries(inWeekStartingAt: weekStart, calendar: calendar))
        return WeekStrip.markedDays(entryDays: weekEntries.map(\.day), calendar: calendar)
    }
}
