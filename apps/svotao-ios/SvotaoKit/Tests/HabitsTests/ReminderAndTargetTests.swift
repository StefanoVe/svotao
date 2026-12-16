import Foundation
import Testing
import NutritionCore
@testable import Habits

private struct ReminderClock {
    let calendar: Calendar
    /// Wednesday 2026-12-16, 08:00 Europe/Rome.
    let now: Date

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        self.calendar = calendar
        self.now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 8))!
    }

    /// Local time `daysAgo` days before today at hh:mm.
    func at(daysAgo: Int, hour: Int, minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }
}

// MARK: - Reminders

@Test func usualMinuteIsTheMedianOfFirstLogsPerDay() {
    let clock = ReminderClock()
    // First breakfast logs on five days: 07:00, 07:30, 08:00, 08:30, 09:00 -> median 08:00.
    // The second log on day 1 is later and must not count.
    let items = [
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 1, hour: 7)),
        LoggedItem(key: "b", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 1, hour: 9)),
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 2, hour: 7, minute: 30)),
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 3, hour: 8)),
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 4, hour: 8, minute: 30)),
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: 5, hour: 9)),
        // Other slots are ignored.
        LoggedItem(key: "c", mealSlot: .lunch, loggedAt: clock.at(daysAgo: 1, hour: 13)),
    ]

    let usual = ReminderModel.usualMinute(for: .breakfast, items: items, now: clock.now, calendar: clock.calendar)

    #expect(usual == 8 * 60)
    #expect(ReminderModel.reminderMinute(usual: 8 * 60) == 8 * 60 + 30)
}

@Test func usualMinuteNeedsFourDays() {
    let clock = ReminderClock()
    let threeDays = [1, 2, 3].map {
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: $0, hour: 8)) }
    #expect(ReminderModel.usualMinute(for: .breakfast, items: threeDays, now: clock.now, calendar: clock.calendar) == nil)

    let fourDays = [1, 2, 3, 4].map {
        LoggedItem(key: "a", mealSlot: .breakfast, loggedAt: clock.at(daysAgo: $0, hour: 8)) }
    #expect(ReminderModel.usualMinute(for: .breakfast, items: fourDays, now: clock.now, calendar: clock.calendar) == 8 * 60)
}

@Test func planHasOneReminderPerSlotPerDayForSevenDays() {
    let clock = ReminderClock()
    let usual: [MealSlot: Int] = [.breakfast: 8 * 60, .lunch: 12 * 60, .dinner: 19 * 60, .snack: 15 * 60]

    let planned = ReminderModel.plan(
        from: clock.now, usualMinutes: usual, loggedSlotsToday: [], calendar: clock.calendar)

    #expect(planned.count == 7 * 4)
    #expect(Set(planned.map(\.identifier)).count == planned.count)
    for slot in MealSlot.allCases {
        #expect(planned.filter { $0.slot == slot }.count == 7)
    }
    #expect(planned.first?.identifier == "meal-breakfast-2026-12-16")
    #expect(planned.allSatisfy { $0.fireDate > clock.now })
}

@Test func loggedSlotTodayIsSkippedButLaterDaysStay() {
    let clock = ReminderClock()
    let usual: [MealSlot: Int] = [.breakfast: 8 * 60, .lunch: 12 * 60]

    let planned = ReminderModel.plan(
        from: clock.now, usualMinutes: usual, loggedSlotsToday: [.breakfast],
        calendar: clock.calendar)

    // Breakfast is already logged today (US4-2): no breakfast reminder today, but tomorrow stays.
    #expect(!planned.contains { $0.identifier == "meal-breakfast-2026-12-16" })
    #expect(planned.contains { $0.identifier == "meal-breakfast-2026-12-17" })
    #expect(planned.contains { $0.identifier == "meal-lunch-2026-12-16" })
    #expect(planned.count == 6 + 7)
}

@Test func pastTodayTimesAreSkipped() {
    let clock = ReminderClock()
    // Usual breakfast 07:00 -> reminder 07:30, already past at 08:00 today.
    let planned = ReminderModel.plan(
        from: clock.now, usualMinutes: [.breakfast: 7 * 60], loggedSlotsToday: [],
        calendar: clock.calendar)

    #expect(planned.count == 6)
    #expect(!planned.contains { $0.identifier == "meal-breakfast-2026-12-16" })
}

// MARK: - Target advisor

/// Daily weights for 21 days (from 20 days ago to today) moving at `slopePerWeek`.
private func weightSeries(clock: ReminderClock, slopePerWeek: Double, startKg: Double = 80) -> [WeightPoint] {
    (0...20).map { index in
        WeightPoint(
            date: clock.at(daysAgo: 20 - index, hour: 7),
            kg: startKg + slopePerWeek / 7 * Double(index))
    }
}

@Test func stalledWeightWithLossGoalProposesCappedReduction() throws {
    let clock = ReminderClock()
    let points = weightSeries(clock: clock, slopePerWeek: 0)

    let proposal = try #require(AdaptiveTargetAdvisor.proposal(
        points: points, currentKcal: 2000, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar))

    // (-0.5 - 0) * 7700 / 7 = -550 kcal, clamped to -300.
    #expect(proposal.currentKcal == 2000)
    #expect(proposal.proposedKcal == 1700)
    #expect(abs(proposal.observedRateKgPerWeek) < 1e-9)
    #expect(proposal.goalRateKgPerWeek == -0.5)
}

@Test func proposalIsFlooredAt1200() throws {
    let clock = ReminderClock()
    let points = weightSeries(clock: clock, slopePerWeek: 0)

    let proposal = try #require(AdaptiveTargetAdvisor.proposal(
        points: points, currentKcal: 1300, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar))

    // 1300 - 300 = 1000, raised to the 1200 floor.
    #expect(proposal.proposedKcal == 1200)
}

@Test func proposalDeltaIsRoundedToTens() throws {
    let clock = ReminderClock()
    let points = weightSeries(clock: clock, slopePerWeek: 0)

    let proposal = try #require(AdaptiveTargetAdvisor.proposal(
        points: points, currentKcal: 2000, goalRateKgPerWeek: 0.25,
        now: clock.now, calendar: clock.calendar))

    // 0.25 * 7700 / 7 = +275 kcal -> 2275, rounded to 2280.
    #expect(proposal.proposedKcal == 2280)
}

@Test func onTrackWeightProposesNothing() {
    let clock = ReminderClock()
    let points = weightSeries(clock: clock, slopePerWeek: -0.5)

    let proposal = AdaptiveTargetAdvisor.proposal(
        points: points, currentKcal: 2000, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar)

    #expect(proposal == nil)
}

@Test func smallDeviationWithinToleranceProposesNothing() {
    let clock = ReminderClock()
    // Observed -0.4 kg/week against a -0.5 goal: 0.1 difference, within 0.15.
    let points = weightSeries(clock: clock, slopePerWeek: -0.4)

    let proposal = AdaptiveTargetAdvisor.proposal(
        points: points, currentKcal: 2000, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar)

    #expect(proposal == nil)
}

@Test func tooFewPointsOrTooShortSpanProposesNothing() {
    let clock = ReminderClock()
    // Three points spanning 20 days: not enough points.
    let three = [0, 10, 20].map {
        WeightPoint(date: clock.at(daysAgo: 20 - $0, hour: 7), kg: 80)
    }
    #expect(AdaptiveTargetAdvisor.proposal(
        points: three, currentKcal: 2000, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar) == nil)

    // Four points spanning only 10 days: span too short.
    let short = [10, 7, 4, 0].map {
        WeightPoint(date: clock.at(daysAgo: $0, hour: 7), kg: 80)
    }
    #expect(AdaptiveTargetAdvisor.proposal(
        points: short, currentKcal: 2000, goalRateKgPerWeek: -0.5,
        now: clock.now, calendar: clock.calendar) == nil)
}
