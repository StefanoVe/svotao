import Foundation
import Testing
import NutritionCore
@testable import Habits

private let clock = HabitsTestClock(nowHour: 9)

@Test func sameBreakfastOnRecentWeekdaysIsTheTopSuggestion() {
    var items = [0, 1, 2, 5, 6].map { clock.item("oatmeal", .breakfast, daysAgo: $0, hour: 8, minute: 10) }
    items.append(clock.item("coffee", .breakfast, daysAgo: 4, hour: 8))
    items.append(clock.item("toast", .breakfast, daysAgo: 9, hour: 7, minute: 40))
    items.append(clock.item("toast", .breakfast, daysAgo: 12, hour: 7, minute: 45))
    items.append(clock.item("yogurt", .breakfast, daysAgo: 3, hour: 9))
    items += [0, 1, 2, 5, 6].map { clock.item("pasta", .dinner, daysAgo: $0, hour: 20) }

    let patterns = HabitEngine.patterns(from: items, now: clock.now, calendar: clock.calendar)
    let suggestions = HabitEngine.suggestions(patterns: patterns, now: clock.now, calendar: clock.calendar)

    #expect(suggestions.first?.key == "oatmeal")
    #expect(suggestions.first?.mealSlot == .breakfast)
    #expect(suggestions.first?.weekdayType == .weekday)
    #expect(suggestions.first?.medianMinuteOfDay == 8 * 60 + 10)
    #expect(suggestions.allSatisfy { $0.mealSlot == .breakfast })
    #expect(suggestions.count <= 5)
}

private let bagelAndBrunch: [LoggedItem] = [
    clock.item("bagel", .breakfast, daysAgo: 1, hour: 8),
    clock.item("bagel", .breakfast, daysAgo: 2, hour: 8),
    clock.item("brunch", .breakfast, daysAgo: 3, hour: 10),
    clock.item("brunch", .breakfast, daysAgo: 4, hour: 10),
]

private typealias WindowRow = Row<(items: [LoggedItem], onSaturday: Bool, keys: [String], scores: [String: Double], type: WeekdayType?)>

private let habitWindowRows: [WindowRow] = [
    .init("recent occurrences weigh more than old ones",
          ([clock.item("old", .breakfast, daysAgo: 14, hour: 8), clock.item("fresh", .breakfast, daysAgo: 7, hour: 8)],
           false, ["fresh", "old"], ["fresh": 0.5, "old": 0.25], nil)),
    .init("occurrences outside the window are ignored",
          ([clock.item("ancient", .breakfast, daysAgo: 40, hour: 8),
            LoggedItem(key: "future", mealSlot: .breakfast, loggedAt: clock.now.addingTimeInterval(3600))], false, [], [:], nil)),
    .init("weekday habit is suggested on a weekday", (bagelAndBrunch, false, ["bagel"], [:], .weekday)),
    .init("weekend habit is suggested on a Saturday", (bagelAndBrunch, true, ["brunch"], [:], .weekend)),
]

@Test(arguments: habitWindowRows)
private func windowScoresAndDayTypeSeparateHabits(_ row: WindowRow) {
    let value = row.value
    let patterns = HabitEngine.patterns(from: value.items, now: clock.now, calendar: clock.calendar)
    if value.keys.isEmpty {
        #expect(patterns.isEmpty)
    }
    let saturday = clock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9))!
    let suggestions = HabitEngine.suggestions(patterns: patterns, now: value.onSaturday ? saturday : clock.now, calendar: clock.calendar)
    #expect(suggestions.map(\.key) == value.keys)
    for (key, score) in value.scores {
        #expect(abs((patterns.first { $0.key == key }?.score ?? -1) - score) < 1e-9, "\(key)")
    }
    if let expectedType = value.type {
        #expect(suggestions.first?.weekdayType == expectedType)
    }
}
