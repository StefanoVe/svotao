import Foundation
import Testing
import NutritionCore
@testable import Habits

private struct HabitClock {
    let calendar: Calendar
    /// Wednesday 2026-12-16, 09:00 Europe/Rome (a weekday morning).
    let now: Date

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        self.calendar = calendar
        self.now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9))!
    }

    /// Local time `daysAgo` days before today at hh:mm.
    func at(daysAgo: Int, hour: Int, minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }
}

@Test func sameBreakfastOnRecentWeekdaysIsTheTopSuggestion() {
    let clock = HabitClock()
    // Oatmeal at breakfast on 5 of the last 7 weekdays (daysAgo 0, 1, 2, 5, 6 are Wed, Tue, Mon, Fri, Thu).
    var items = [0, 1, 2, 5, 6].map {
        LoggedItem(key: "oatmeal", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: $0, hour: 8, minute: 10))
    }
    // Noise: other breakfasts (weekend, older, one-off) and a dinner on the same weekdays.
    items.append(LoggedItem(key: "coffee", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 4, hour: 8)))
    items.append(LoggedItem(key: "toast", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 9, hour: 7, minute: 40)))
    items.append(LoggedItem(key: "toast", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 12, hour: 7, minute: 45)))
    items.append(LoggedItem(key: "yogurt", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 3, hour: 9)))
    for daysAgo in [0, 1, 2, 5, 6] {
        items.append(LoggedItem(key: "pasta", mealSlot: .dinner, loggedAt: clock.at(daysAgo: daysAgo, hour: 20)))
    }

    let patterns = HabitEngine.patterns(from: items, now: clock.now, calendar: clock.calendar)
    let suggestions = HabitEngine.suggestions(patterns: patterns, now: clock.now, calendar: clock.calendar)

    #expect(suggestions.first?.key == "oatmeal")
    #expect(suggestions.first?.mealSlot == .breakfast)
    #expect(suggestions.first?.weekdayType == .weekday)
    #expect(suggestions.first?.medianMinuteOfDay == 8 * 60 + 10)
    #expect(suggestions.allSatisfy { $0.mealSlot == .breakfast })
    #expect(suggestions.count <= 5)
}

@Test func recentOccurrencesWeighMoreThanOldOnes() {
    let clock = HabitClock()
    let items = [
        // Same weekday (Wednesday), same slot and time: the only difference is age.
        LoggedItem(key: "old", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 14, hour: 8)),
        LoggedItem(key: "fresh", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 7, hour: 8)),
    ]

    let patterns = HabitEngine.patterns(from: items, now: clock.now, calendar: clock.calendar)
    let old = patterns.first { $0.key == "old" }
    let fresh = patterns.first { $0.key == "fresh" }

    // One occurrence aged one half-life (7 days) scores exactly 0.5; aged 14 days, 0.25.
    #expect(abs((fresh?.score ?? -1) - 0.5) < 1e-9)
    #expect(abs((old?.score ?? -1) - 0.25) < 1e-9)

    let suggestions = HabitEngine.suggestions(patterns: patterns, now: clock.now, calendar: clock.calendar)
    #expect(suggestions.map(\.key) == ["fresh", "old"])
}

@Test func occurrencesOutsideTheWindowAreIgnored() {
    let clock = HabitClock()
    let items = [
        LoggedItem(key: "ancient", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 40, hour: 8)),
        LoggedItem(key: "future", mealSlot: .breakfast, loggedAt: clock.now.addingTimeInterval(3600)),
    ]

    let patterns = HabitEngine.patterns(from: items, now: clock.now, calendar: clock.calendar)

    #expect(patterns.isEmpty)
}

@Test func weekdayAndWeekendHabitsAreSeparated() {
    let clock = HabitClock()
    // Bagel on weekdays only: Tuesday and Monday.
    // Brunch on the weekend only: Sunday and Saturday.
    let items = [
        LoggedItem(key: "bagel", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 1, hour: 8)),
        LoggedItem(key: "bagel", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 2, hour: 8)),
        LoggedItem(key: "brunch", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 3, hour: 10)),
        LoggedItem(key: "brunch", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 4, hour: 10)),
    ]

    let patterns = HabitEngine.patterns(from: items, now: clock.now, calendar: clock.calendar)

    let bagel = patterns.filter { $0.key == "bagel" }
    let brunch = patterns.filter { $0.key == "brunch" }
    #expect(bagel.map(\.weekdayType) == [.weekday])
    #expect(brunch.map(\.weekdayType) == [.weekend])

    // On a weekday morning only the weekday habit is suggested.
    let weekdaySuggestions = HabitEngine.suggestions(patterns: patterns, now: clock.now, calendar: clock.calendar)
    #expect(weekdaySuggestions.map(\.key) == ["bagel"])

    // On Saturday morning (2026-12-19, 09:00) only the weekend habit is suggested.
    let saturday = clock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9))!
    let weekendSuggestions = HabitEngine.suggestions(patterns: patterns, now: saturday, calendar: clock.calendar)
    #expect(weekendSuggestions.map(\.key) == ["brunch"])
    #expect(weekendSuggestions.first?.weekdayType == .weekend)
}
