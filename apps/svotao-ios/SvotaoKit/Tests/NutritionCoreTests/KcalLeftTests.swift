import Foundation
import NutritionCore
import Testing

@Suite struct KcalLeftTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }()

    private func day(_ value: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: value)!
    }

    @Test func kcalLeftWhenUnderTarget() {
        let entries = [KcalEntry(day: day("2026-12-18 08:00"), kcal: 500)]
        let result = KcalLeft.perDay(entries, target: 2000, calendar: calendar)
        #expect(result.count == 1)
        #expect(result[0].progress.state == .left(1500))
    }

    @Test func kcalOverTarget() {
        let entries = [
            KcalEntry(day: day("2026-12-18 08:00"), kcal: 1200),
            KcalEntry(day: day("2026-12-18 13:00"), kcal: 1000),
        ]
        let result = KcalLeft.perDay(entries, target: 2000, calendar: calendar)
        #expect(result[0].progress.state == .over(200))
    }

    @Test func exactlyZeroLeft() {
        let entries = [KcalEntry(day: day("2026-12-18 20:00"), kcal: 2000)]
        let result = KcalLeft.perDay(entries, target: 2000, calendar: calendar)
        #expect(result[0].progress.state == .left(0))
    }

    @Test func noTargetKeepsOnlyTheEatenValue() {
        let entries = [KcalEntry(day: day("2026-12-18 08:00"), kcal: 430.4)]
        let result = KcalLeft.perDay(entries, target: nil, calendar: calendar)
        #expect(result[0].progress.state == .noTarget(eaten: 430))
    }

    @Test func entriesOnSeveralDaysGiveOneResultPerDayInOrder() {
        let entries = [
            KcalEntry(day: day("2026-12-19 12:00"), kcal: 300),
            KcalEntry(day: day("2026-12-18 08:00"), kcal: 500),
            KcalEntry(day: day("2026-12-18 19:30"), kcal: 700),
        ]
        let result = KcalLeft.perDay(entries, target: 2000, calendar: calendar)
        #expect(result.count == 2)
        #expect(result[0].day == calendar.startOfDay(for: day("2026-12-18 00:00")))
        #expect(result[0].progress.state == .left(800))
        #expect(result[1].day == calendar.startOfDay(for: day("2026-12-19 00:00")))
        #expect(result[1].progress.state == .left(1700))
    }

    @Test func noEntriesGivesNoRows() {
        #expect(KcalLeft.perDay([], target: 2000, calendar: calendar).isEmpty)
    }
}
