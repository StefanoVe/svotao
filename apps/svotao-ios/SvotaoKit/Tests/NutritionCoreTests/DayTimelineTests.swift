import Foundation
import Testing
@testable import NutritionCore

private func moment(
    _ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0
) -> Date {
    calendar.date(from: DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
}

private typealias TimelineRow = Row<(now: Date, calendar: Calendar, nextMidnight: Date, reload: Date)>

private let timelineRows: [TimelineRow] = [
    .init("midday reloads in an hour", (
        moment(utc, 2026, 12, 17, 12), utc,
        moment(utc, 2026, 12, 18, 0), moment(utc, 2026, 12, 17, 13))),
    .init("23:30 reloads just after midnight", (
        moment(utc, 2026, 12, 17, 23, 30), utc,
        moment(utc, 2026, 12, 18, 0), moment(utc, 2026, 12, 18, 0, 1))),
    .init("23:59:30 reloads just after midnight", (
        moment(utc, 2026, 12, 17, 23, 59, 30), utc,
        moment(utc, 2026, 12, 18, 0), moment(utc, 2026, 12, 18, 0, 1))),
    .init("Rome spring change, 23 hour day", (
        moment(rome, 2026, 3, 29, 23, 30), rome,
        moment(rome, 2026, 3, 30, 0), moment(rome, 2026, 3, 30, 0, 1))),
    .init("Rome autumn change, 25 hour day", (
        moment(rome, 2026, 10, 25, 23, 30), rome,
        moment(rome, 2026, 10, 26, 0), moment(rome, 2026, 10, 26, 0, 1))),
    .init("Rome spring change at midday", (
        moment(rome, 2026, 3, 29, 12), rome,
        moment(rome, 2026, 3, 30, 0), moment(rome, 2026, 3, 29, 13))),
]

@Test(arguments: timelineRows)
private func timelineDatesFollowTheDay(_ row: TimelineRow) {
    let value = row.value
    #expect(DayTimeline.nextMidnight(after: value.now, calendar: value.calendar) == value.nextMidnight)
    #expect(DayTimeline.reloadDate(after: value.now, calendar: value.calendar) == value.reload)
}

private typealias ActiveEnergyRow = Row<(
    kcal: Double, writtenAt: Date, writtenIn: Calendar, readAt: Date, readIn: Calendar, expected: Double
)>

private let activeEnergyRows: [ActiveEnergyRow] = [
    .init("same day counts", (
        300, moment(utc, 2026, 12, 17, 9), utc, moment(utc, 2026, 12, 17, 20), utc, 300)),
    .init("next day is zero", (
        300, moment(utc, 2026, 12, 17, 9), utc, moment(utc, 2026, 12, 18, 8), utc, 0)),
    .init("same instant in another time zone is zero", (
        300, moment(utc, 2026, 12, 17, 23, 30), utc, moment(utc, 2026, 12, 17, 23, 30), rome, 0)),
    .init("same instant in the same time zone counts", (
        300, moment(rome, 2026, 12, 17, 0, 30), rome, moment(rome, 2026, 12, 17, 0, 45), rome, 300)),
    .init("negative value is stored as zero", (
        -50, moment(utc, 2026, 12, 17, 9), utc, moment(utc, 2026, 12, 17, 10), utc, 0)),
]

@Test(arguments: activeEnergyRows)
private func activeEnergyCountsOnlyOnItsDay(_ row: ActiveEnergyRow) {
    let value = row.value
    let reading = ActiveEnergyReading(kcal: value.kcal, on: value.writtenAt, calendar: value.writtenIn)
    #expect(reading.kcal(on: value.readAt, calendar: value.readIn) == value.expected)
}
