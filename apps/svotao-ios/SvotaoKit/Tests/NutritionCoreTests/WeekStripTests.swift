import Foundation
import Testing
@testable import NutritionCore

/// Monday-first Italian calendar in Europe/Rome (DST applies).
private let rome: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Rome")!
    cal.firstWeekday = 2
    return cal
}()

/// Sunday-first US calendar in UTC.
private let us: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    cal.firstWeekday = 1
    return cal
}()

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, in cal: Calendar) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

/// Reference "today" used by the title and chip tests.
private func today(_ cal: Calendar) -> Date { date(2026, 12, 17, in: cal) }

/// The first week day is `firstWeekday` for both calendars.
@Test func weekStartHonoursFirstWeekdayItalian() {
    let start = WeekStrip.weekStart(containing: date(2026, 12, 17, hour: 15, in: rome), calendar: rome)
    #expect(start == date(2026, 12, 14, in: rome))
    #expect(rome.component(.weekday, from: start) == rome.firstWeekday)
}

@Test func weekStartHonoursFirstWeekdayUS() {
    let start = WeekStrip.weekStart(containing: date(2026, 12, 17, hour: 15, in: us), calendar: us)
    #expect(start == date(2026, 12, 13, in: us))
    #expect(us.component(.weekday, from: start) == 1)
}

@Test func daysReturnsSevenStartOfDayDatesFromFirstWeekday() {
    // Sunday 2026-12-13 is the first day of a Sunday-first week.
    let days = WeekStrip.days(weekStart: date(2026, 12, 13, in: us), calendar: us)
    #expect(days.count == 7)
    #expect(Set(days).count == 7)
    #expect(days == days.sorted())
    #expect(us.component(.weekday, from: days[0]) == us.firstWeekday)
    #expect(days.allSatisfy { us.startOfDay(for: $0) == $0 })
}

/// Week of Monday 2026-03-23 in Rome spans the spring DST change on Sunday 2026-03-29.
@Test func springDSTWeekKeepsMidnightDays() {
    let start = WeekStrip.weekStart(containing: date(2026, 3, 29, hour: 12, in: rome), calendar: rome)
    #expect(start == date(2026, 3, 23, in: rome))

    let days = WeekStrip.days(weekStart: start, calendar: rome)
    #expect(days.count == 7)
    #expect(Set(days).count == 7)
    #expect(days == days.sorted())
    #expect(days.allSatisfy { rome.component(.hour, from: $0) == 0 })
    #expect(days.last == date(2026, 3, 29, in: rome))
    for (previous, next) in zip(days, days.dropFirst()) {
        #expect(rome.dateComponents([.day], from: previous, to: next).day == 1)
    }
}

/// Week of Monday 2026-10-19 in Rome spans the autumn DST change on Sunday 2026-10-25.
@Test func autumnDSTWeekKeepsMidnightDays() {
    let start = WeekStrip.weekStart(containing: date(2026, 10, 25, hour: 12, in: rome), calendar: rome)
    #expect(start == date(2026, 10, 19, in: rome))

    let days = WeekStrip.days(weekStart: start, calendar: rome)
    #expect(days.count == 7)
    #expect(days.allSatisfy { rome.component(.hour, from: $0) == 0 })
    #expect(days.last == date(2026, 10, 25, in: rome))
    for (previous, next) in zip(days, days.dropFirst()) {
        #expect(rome.dateComponents([.day], from: previous, to: next).day == 1)
    }
}

/// A week that crosses the year boundary: Monday 2026-12-28 to Sunday 2027-01-03.
@Test func yearBoundaryWeek() {
    let start = WeekStrip.weekStart(containing: date(2027, 1, 1, hour: 9, in: rome), calendar: rome)
    #expect(start == date(2026, 12, 28, in: rome))

    let days = WeekStrip.days(weekStart: start, calendar: rome)
    #expect(days.contains(date(2027, 1, 1, in: rome)))
    #expect(days.last == date(2027, 1, 3, in: rome))
    #expect(days.count == 7)
}

/// Offsets have no range limit (FR-013): ±520 weeks land on Monday and round-trip.
@Test func farOffsetsRoundTrip() {
    let anchor = today(rome)
    for offset in [-520, -1, 0, 1, 520] {
        let start = WeekStrip.weekStart(offset: offset, from: anchor, calendar: rome)
        #expect(rome.component(.weekday, from: start) == rome.firstWeekday)
        #expect(WeekStrip.offset(of: start, from: anchor, calendar: rome) == offset)
    }
}

/// Offsets round-trip across the DST weeks too.
@Test func offsetOfWeekAcrossDST() {
    let anchor = date(2026, 3, 29, hour: 12, in: rome)
    let start = WeekStrip.weekStart(containing: date(2026, 10, 25, in: rome), calendar: rome)
    let offset = WeekStrip.offset(of: start, from: anchor, calendar: rome)
    #expect(offset == 30)
    #expect(WeekStrip.weekStart(offset: offset, from: anchor, calendar: rome) == start)
}

@Test func titleKindIsTodayYesterdayOrOther() {
    let now = today(us)
    #expect(WeekStrip.titleKind(for: date(2026, 12, 17, hour: 23, in: us), today: now, calendar: us) == .today)
    #expect(WeekStrip.titleKind(for: date(2026, 12, 16, hour: 8, in: us), today: now, calendar: us) == .yesterday)
    #expect(WeekStrip.titleKind(for: date(2026, 12, 15, in: us), today: now, calendar: us) == .other)
    #expect(WeekStrip.titleKind(for: date(2026, 12, 18, in: us), today: now, calendar: us) == .other)
}

@Test func markedDaysNormalisesAndDeduplicates() {
    let marked = WeekStrip.markedDays(
        entryDays: [
            date(2026, 12, 14, hour: 13, in: us),
            date(2026, 12, 14, hour: 0, in: us),
            date(2026, 12, 16, hour: 20, in: us),
        ],
        calendar: us)
    #expect(marked.count == 2)
    #expect(marked.contains(date(2026, 12, 14, in: us)))
    #expect(marked.contains(date(2026, 12, 16, in: us)))
}

/// A chip is selected, today, marked and future from its inputs; future days stay selectable.
@Test func dayChipFlags() {
    let now = today(us)
    let marked: Set<Date> = [date(2026, 12, 16, in: us)]

    let selectedToday = DayChip.make(
        date: date(2026, 12, 17, hour: 10, in: us), selectedDay: date(2026, 12, 17, in: us),
        today: now, markedDays: marked, calendar: us)
    #expect(selectedToday.isSelected)
    #expect(selectedToday.isToday)
    #expect(!selectedToday.hasEntries)
    #expect(!selectedToday.isFuture)

    let markedPast = DayChip.make(
        date: date(2026, 12, 16, in: us), selectedDay: date(2026, 12, 17, in: us),
        today: now, markedDays: marked, calendar: us)
    #expect(markedPast.hasEntries)
    #expect(!markedPast.isSelected)
    #expect(!markedPast.isToday)

    let future = DayChip.make(
        date: date(2026, 12, 20, in: us), selectedDay: date(2026, 12, 20, in: us),
        today: now, markedDays: marked, calendar: us)
    #expect(future.isFuture)
    #expect(future.isSelected)
    #expect(future.date == date(2026, 12, 20, in: us))
}
