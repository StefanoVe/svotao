import Foundation
import MealAssistant
import Testing

private func makeCalendar(_ identifier: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: identifier)!
    return calendar
}

private func day(_ year: Int, _ month: Int, _ dayOfMonth: Int, in calendar: Calendar) -> Date {
    let noon = calendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 12))!
    return calendar.startOfDay(for: noon)
}

private func resolve(_ token: DayToken, today: Date, diaryDay: Date, in calendar: Calendar) -> Date {
    DayResolver(calendar: calendar, now: today).resolve(token, diaryDay: diaryDay)
}

@Suite struct DayResolverTests {
    private let rome = makeCalendar("Europe/Rome")

    private var friday: Date { day(2026, 12, 18, in: rome) }
    private var diaryThursday: Date { day(2026, 12, 10, in: rome) }

    private func resolveFromFriday(_ token: DayToken) -> Date {
        resolve(token, today: friday, diaryDay: diaryThursday, in: rome)
    }

    @Test func noneUsesTheDiaryDay() {
        #expect(resolveFromFriday(DayToken(kind: .none)) == diaryThursday)
    }

    @Test func todayIsToday() {
        #expect(resolveFromFriday(DayToken(kind: .today)) == friday)
    }

    @Test func yesterdayIsOneDayBack() {
        #expect(resolveFromFriday(DayToken(kind: .yesterday)) == day(2026, 12, 17, in: rome))
    }

    @Test func dayBeforeYesterdayIsTwoDaysBack() {
        #expect(resolveFromFriday(DayToken(kind: .dayBeforeYesterday)) == day(2026, 12, 16, in: rome))
    }

    @Test func tomorrowIsRejectedAndTheDiaryDayIsUsed() {
        #expect(resolveFromFriday(DayToken(kind: .tomorrow)) == diaryThursday)
    }

    @Test func weekdayOnTheCurrentWeekdayIsToday() {
        #expect(resolveFromFriday(DayToken(kind: .weekday, weekday: 5)) == friday)
    }

    @Test func weekdayEarlierInTheWeekIsTheMostRecentOne() {
        #expect(resolveFromFriday(DayToken(kind: .weekday, weekday: 1)) == day(2026, 12, 14, in: rome))
    }

    @Test func sundayIsTheDayBeforeTheMondayOfThatWeek() {
        #expect(resolveFromFriday(DayToken(kind: .weekday, weekday: 7)) == day(2026, 12, 13, in: rome))
    }

    @Test func weekdayWithoutValueUsesTheDiaryDay() {
        #expect(resolveFromFriday(DayToken(kind: .weekday)) == diaryThursday)
    }

    @Test func dateWithoutMonthInThePastIsThisMonth() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 10)) == diaryThursday)
    }

    @Test func dateWithoutMonthInTheFutureIsThePreviousMonth() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 25)) == day(2026, 11, 25, in: rome))
    }

    @Test func dateWithMonthInTheFutureIsThePreviousYear() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 25, month: 12)) == day(2025, 12, 25, in: rome))
    }

    @Test func dateWithMonthInThePastIsThisYear() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 31, month: 1)) == day(2026, 1, 31, in: rome))
    }

    @Test func dateThatDoesNotExistInThePreviousMonthUsesTheDiaryDay() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 31)) == diaryThursday)
    }

    @Test func impossibleDateUsesTheDiaryDay() {
        #expect(resolveFromFriday(DayToken(kind: .date, dayOfMonth: 30, month: 2)) == diaryThursday)
    }

    @Test func dateWithoutDayOfMonthUsesTheDiaryDay() {
        #expect(resolveFromFriday(DayToken(kind: .date)) == diaryThursday)
    }

    @Test func yesterdayAcrossTheSpringDstChangeIsTheDayBefore() {
        let monday = day(2026, 3, 30, in: rome)
        let resolved = resolve(DayToken(kind: .yesterday), today: monday, diaryDay: monday, in: rome)
        #expect(resolved == day(2026, 3, 29, in: rome))
    }

    @Test func sundayAcrossTheSpringDstChangeIsResolved() {
        let monday = day(2026, 3, 30, in: rome)
        let resolved = resolve(DayToken(kind: .weekday, weekday: 7), today: monday, diaryDay: monday, in: rome)
        #expect(resolved == day(2026, 3, 29, in: rome))
    }

    @Test func dayBeforeYesterdayAcrossTheAutumnDstChangeIsResolved() {
        let monday = day(2026, 10, 26, in: rome)
        let resolved = resolve(DayToken(kind: .dayBeforeYesterday), today: monday, diaryDay: monday, in: rome)
        #expect(resolved == day(2026, 10, 24, in: rome))
    }

    @Test func sundayAcrossTheAutumnDstChangeIsResolved() {
        let monday = day(2026, 10, 26, in: rome)
        let resolved = resolve(DayToken(kind: .weekday, weekday: 7), today: monday, diaryDay: monday, in: rome)
        #expect(resolved == day(2026, 10, 25, in: rome))
    }

    @Test func yearBoundaryResolvesWeekdayIntoTheEndOfPreviousYear() {
        let newYearWeek = day(2027, 1, 2, in: rome)
        let resolved = resolve(DayToken(kind: .weekday, weekday: 5), today: newYearWeek, diaryDay: newYearWeek, in: rome)
        #expect(resolved == day(2027, 1, 1, in: rome))
    }

    @Test func yearBoundaryResolvesDateWithoutMonthIntoPreviousMonth() {
        let newYearWeek = day(2027, 1, 2, in: rome)
        let resolved = resolve(DayToken(kind: .date, dayOfMonth: 31), today: newYearWeek, diaryDay: newYearWeek, in: rome)
        #expect(resolved == day(2026, 12, 31, in: rome))
    }

    @Test func yearBoundaryResolvesYesterdayIntoNewYearsDay() {
        let newYearsDay = day(2027, 1, 1, in: rome)
        let resolved = resolve(DayToken(kind: .yesterday), today: newYearsDay, diaryDay: newYearsDay, in: rome)
        #expect(resolved == day(2026, 12, 31, in: rome))
    }

    @Test func injectedCalendarDecidesWhatTodayIs() {
        let losAngeles = makeCalendar("America/Los_Angeles")
        let romeMidnightOfFriday = day(2026, 12, 18, in: rome)
        let resolved = resolve(
            DayToken(kind: .today), today: romeMidnightOfFriday, diaryDay: romeMidnightOfFriday, in: losAngeles)
        #expect(resolved == day(2026, 12, 17, in: losAngeles))
    }
}
