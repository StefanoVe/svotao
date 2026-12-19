import Foundation
import NutritionCore
import Testing

private func romeDay(_ value: String) -> Date {
    let formatter = DateFormatter()
    formatter.calendar = rome
    formatter.timeZone = rome.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: value)!
}

private typealias KcalDayRow = Row<(entries: [KcalEntry], target: Double?, expected: [ProgressState])>

private let kcalDays: [KcalDayRow] = [
    .init("left under target", ([KcalEntry(day: romeDay("2026-12-18 08:00"), kcal: 500)], 2000, [.left(1500)])),
    .init("over target", ([KcalEntry(day: romeDay("2026-12-18 08:00"), kcal: 1200), KcalEntry(day: romeDay("2026-12-18 13:00"), kcal: 1000)],
                           2000, [.over(200)])),
    .init("exactly zero left", ([KcalEntry(day: romeDay("2026-12-18 20:00"), kcal: 2000)], 2000, [.left(0)])),
    .init("no target keeps only the eaten value", ([KcalEntry(day: romeDay("2026-12-18 08:00"), kcal: 430.4)], nil, [.noTarget(eaten: 430)])),
    .init("no entries give no rows", ([], 2000, [])),
]

@Test(arguments: kcalDays)
private func kcalLeftPerDayStates(_ row: KcalDayRow) {
    let result = KcalLeft.perDay(row.value.entries, target: row.value.target, calendar: rome)
    #expect(result.map(\.progress.state) == row.value.expected)
}

@Test func entriesOnSeveralDaysGiveOneResultPerDayInOrder() {
    let entries = [KcalEntry(day: romeDay("2026-12-19 12:00"), kcal: 300), KcalEntry(day: romeDay("2026-12-18 08:00"), kcal: 500),
                   KcalEntry(day: romeDay("2026-12-18 19:30"), kcal: 700)]
    let result = KcalLeft.perDay(entries, target: 2000, calendar: rome)
    #expect(result.count == 2)
    #expect(result[0].day == rome.startOfDay(for: romeDay("2026-12-18 00:00")))
    #expect(result[0].progress.state == .left(800))
    #expect(result[1].day == rome.startOfDay(for: romeDay("2026-12-19 00:00")))
    #expect(result[1].progress.state == .left(1700))
}
