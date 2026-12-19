import Foundation
import Testing
@testable import NutritionCore

private func today(_ calendar: Calendar) -> Date { date(2026, 12, 17, in: calendar) }

private typealias WeekRow = Row<(calendar: Calendar, day: Date, first: Date, last: Date)>

private let weekRows: [WeekRow] = [
    .init("Italian week starts on Monday", (rome, date(2026, 12, 17, hour: 15, in: rome), date(2026, 12, 14, in: rome), date(2026, 12, 20, in: rome))),
    .init("US week starts on Sunday", (utc, date(2026, 12, 17, hour: 15), date(2026, 12, 13), date(2026, 12, 19))),
    .init("spring DST week keeps midnight days", (rome, date(2026, 3, 29, hour: 12, in: rome), date(2026, 3, 23, in: rome), date(2026, 3, 29, in: rome))),
    .init("autumn DST week keeps midnight days", (rome, date(2026, 10, 25, hour: 12, in: rome), date(2026, 10, 19, in: rome), date(2026, 10, 25, in: rome))),
    .init("year boundary week", (rome, date(2027, 1, 1, hour: 9, in: rome), date(2026, 12, 28, in: rome), date(2027, 1, 3, in: rome))),
]

@Test(arguments: weekRows)
private func weekStartAndSevenDays(_ row: WeekRow) {
    let cal = row.value.calendar
    let start = WeekStrip.weekStart(containing: row.value.day, calendar: cal)
    #expect(start == row.value.first)
    #expect(cal.component(.weekday, from: start) == cal.firstWeekday)

    let days = WeekStrip.days(weekStart: start, calendar: cal)
    #expect(days.count == 7)
    #expect(Set(days).count == 7)
    #expect(days == days.sorted())
    #expect([days.first, days.last] == [row.value.first, row.value.last])
    #expect(days.contains(cal.startOfDay(for: row.value.day)))
    #expect(days.allSatisfy { cal.startOfDay(for: $0) == $0 })
    for (previous, next) in zip(days, days.dropFirst()) {
        #expect(cal.dateComponents([.day], from: previous, to: next).day == 1)
    }
}

private typealias OffsetRow = Row<(offset: Int, anchor: Date, expectedStart: Date?)>

private let offsetRows: [OffsetRow] = [
    .init("offset -520 round trips", (-520, today(rome), nil)),
    .init("offset -1 round trips", (-1, today(rome), nil)),
    .init("offset 0 round trips", (0, today(rome), nil)),
    .init("offset 1 round trips", (1, today(rome), nil)),
    .init("offset 520 round trips", (520, today(rome), nil)),
    .init("offset across DST lands on the autumn week", (30, date(2026, 3, 29, hour: 12, in: rome), date(2026, 10, 19, in: rome))),
]

@Test(arguments: offsetRows)
private func weekOffsetsRoundTrip(_ row: OffsetRow) {
    let start = WeekStrip.weekStart(offset: row.value.offset, from: row.value.anchor, calendar: rome)
    #expect(rome.component(.weekday, from: start) == rome.firstWeekday)
    #expect(WeekStrip.offset(of: start, from: row.value.anchor, calendar: rome) == row.value.offset)
    #expect(WeekStrip.weekStart(offset: row.value.offset, from: row.value.anchor, calendar: rome) == start)
    if let expectedStart = row.value.expectedStart {
        #expect(start == expectedStart)
    }
}

private typealias TitleKindRow = Row<(day: Date, expected: DayTitleKind)>

private let titleKindRows: [TitleKindRow] = [
    .init("today late in the day", (date(2026, 12, 17, hour: 23), .today)),
    .init("yesterday morning", (date(2026, 12, 16, hour: 8), .yesterday)),
    .init("two days ago is other", (date(2026, 12, 15), .other)),
    .init("tomorrow is other", (date(2026, 12, 18), .other)),
]

@Test(arguments: titleKindRows)
private func titleKindIsTodayYesterdayOrOther(_ row: TitleKindRow) {
    #expect(WeekStrip.titleKind(for: row.value.day, today: today(utc), calendar: utc) == row.value.expected)
}

@Test func markedDaysNormalisesAndDeduplicates() {
    let marked = WeekStrip.markedDays(
        entryDays: [date(2026, 12, 14, hour: 13), date(2026, 12, 14, hour: 0), date(2026, 12, 16, hour: 20)],
        calendar: utc)
    #expect(marked.count == 2)
    #expect(marked.contains(date(2026, 12, 14)))
    #expect(marked.contains(date(2026, 12, 16)))
}

private typealias DayChipRow = Row<(day: Date, selectedDay: Date, isSelected: Bool, isToday: Bool, hasEntries: Bool, isFuture: Bool, expectedDate: Date?)>

private let dayChipRows: [DayChipRow] = [
    .init("selected today without entries", (date(2026, 12, 17, hour: 10), date(2026, 12, 17), true, true, false, false, nil)),
    .init("marked past day", (date(2026, 12, 16), date(2026, 12, 17), false, false, true, false, nil)),
    .init("selected future day", (date(2026, 12, 20), date(2026, 12, 20), true, false, false, true, date(2026, 12, 20))),
]

@Test(arguments: dayChipRows)
private func dayChipFlags(_ row: DayChipRow) {
    let value = row.value
    let chip = DayChip.make(
        date: value.day, selectedDay: value.selectedDay, today: today(utc), markedDays: [date(2026, 12, 16)], calendar: utc)
    #expect([chip.isSelected, chip.isToday, chip.hasEntries, chip.isFuture] == [value.isSelected, value.isToday, value.hasEntries, value.isFuture])
    if let expectedDate = value.expectedDate {
        #expect(chip.date == expectedDate)
    }
}
