import Foundation
import MealAssistant
import Testing

typealias DayInput = (token: DayToken, zone: String, today: DateComponents, diaryDay: DateComponents, expected: DateComponents)

private func d(_ year: Int, _ month: Int, _ day: Int) -> DateComponents {
    DateComponents(year: year, month: month, day: day)
}

private func dayRow(
    _ label: String, _ token: DayToken, zone: String = "Europe/Rome", today: DateComponents = d(2026, 12, 18), diaryDay: DateComponents = d(2026, 12, 10),
    _ expected: DateComponents
) -> Row<DayInput> {
    Row(label, (token, zone, today, diaryDay, expected))
}

private func makeCalendar(_ identifier: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: identifier)!
    return calendar
}

private func startOfDay(_ components: DateComponents, in calendar: Calendar) -> Date {
    var noon = components
    noon.hour = 12
    return calendar.startOfDay(for: calendar.date(from: noon)!)
}

private func resolved(_ input: DayInput) -> Date {
    let today = startOfDay(input.today, in: makeCalendar("Europe/Rome"))
    let diaryDay = startOfDay(input.diaryDay, in: makeCalendar("Europe/Rome"))
    return DayResolver(calendar: makeCalendar(input.zone), now: today).resolve(input.token, diaryDay: diaryDay)
}

private func expectedDate(_ input: DayInput) -> Date {
    startOfDay(input.expected, in: makeCalendar(input.zone))
}

private let relativeDayRows: [Row<DayInput>] = [
    dayRow("none uses the diary day", DayToken(kind: .none), d(2026, 12, 10)),
    dayRow("today is today", DayToken(kind: .today), d(2026, 12, 18)),
    dayRow("yesterday is one day back", DayToken(kind: .yesterday), d(2026, 12, 17)),
    dayRow("day before yesterday is two days back", DayToken(kind: .dayBeforeYesterday), d(2026, 12, 16)),
    dayRow("tomorrow is rejected and the diary day is used", DayToken(kind: .tomorrow), d(2026, 12, 10)),
    dayRow("injected calendar decides what today is", DayToken(kind: .today), zone: "America/Los_Angeles", diaryDay: d(2026, 12, 18), d(2026, 12, 17)),
]

private let weekdayRows: [Row<DayInput>] = [
    dayRow("weekday on the current weekday is today", DayToken(kind: .weekday, weekday: 5), d(2026, 12, 18)),
    dayRow("weekday earlier in the week is the most recent one", DayToken(kind: .weekday, weekday: 1), d(2026, 12, 14)),
    dayRow("sunday is the day before the monday of that week", DayToken(kind: .weekday, weekday: 7), d(2026, 12, 13)),
    dayRow("weekday without value uses the diary day", DayToken(kind: .weekday), d(2026, 12, 10)),
]

private let explicitDateRows: [Row<DayInput>] = [
    dayRow("date without month in the past is this month", DayToken(kind: .date, dayOfMonth: 10), d(2026, 12, 10)),
    dayRow("date without month in the future is the previous month", DayToken(kind: .date, dayOfMonth: 25), d(2026, 11, 25)),
    dayRow("date with month in the future is the previous year", DayToken(kind: .date, dayOfMonth: 25, month: 12), d(2025, 12, 25)),
    dayRow("date with month in the past is this year", DayToken(kind: .date, dayOfMonth: 31, month: 1), d(2026, 1, 31)),
    dayRow("date missing in the previous month uses the diary day", DayToken(kind: .date, dayOfMonth: 31), d(2026, 12, 10)),
    dayRow("impossible date uses the diary day", DayToken(kind: .date, dayOfMonth: 30, month: 2), d(2026, 12, 10)),
    dayRow("date without day of month uses the diary day", DayToken(kind: .date), d(2026, 12, 10)),
]

private let dstAndYearBoundaryRows: [Row<DayInput>] = [
    dayRow("yesterday across the spring DST change", DayToken(kind: .yesterday), today: d(2026, 3, 30), diaryDay: d(2026, 3, 30), d(2026, 3, 29)),
    dayRow("sunday across the spring DST change", DayToken(kind: .weekday, weekday: 7), today: d(2026, 3, 30), diaryDay: d(2026, 3, 30), d(2026, 3, 29)),
    dayRow(
        "day before yesterday across the autumn DST change", DayToken(kind: .dayBeforeYesterday), today: d(2026, 10, 26), diaryDay: d(2026, 10, 26),
        d(2026, 10, 24)),
    dayRow("sunday across the autumn DST change", DayToken(kind: .weekday, weekday: 7), today: d(2026, 10, 26), diaryDay: d(2026, 10, 26), d(2026, 10, 25)),
    dayRow(
        "year boundary resolves a weekday into the end of the previous year", DayToken(kind: .weekday, weekday: 5), today: d(2027, 1, 2),
        diaryDay: d(2027, 1, 2), d(2027, 1, 1)),
    dayRow(
        "year boundary resolves a date without month into the previous month", DayToken(kind: .date, dayOfMonth: 31), today: d(2027, 1, 2),
        diaryDay: d(2027, 1, 2), d(2026, 12, 31)),
    dayRow(
        "year boundary resolves yesterday into the previous year", DayToken(kind: .yesterday), today: d(2027, 1, 1), diaryDay: d(2027, 1, 1),
        d(2026, 12, 31)),
]

@Suite struct DayResolverTests {
    @Test(arguments: relativeDayRows) func relativeDaysResolveFromToday(_ row: Row<DayInput>) {
        #expect(resolved(row.value) == expectedDate(row.value))
    }

    @Test(arguments: weekdayRows) func weekdaysResolveToTheMostRecentOccurrence(_ row: Row<DayInput>) {
        #expect(resolved(row.value) == expectedDate(row.value))
    }

    @Test(arguments: explicitDateRows) func explicitDatesResolveToTheMostRecentPastDate(_ row: Row<DayInput>) {
        #expect(resolved(row.value) == expectedDate(row.value))
    }

    @Test(arguments: dstAndYearBoundaryRows) func dstAndYearBoundariesResolveToTheRightDay(_ row: Row<DayInput>) {
        #expect(resolved(row.value) == expectedDate(row.value))
    }
}
