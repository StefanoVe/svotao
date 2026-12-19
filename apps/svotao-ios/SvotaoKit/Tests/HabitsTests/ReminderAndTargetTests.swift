import Foundation
import Testing
import NutritionCore
@testable import Habits

private let clock = HabitsTestClock(nowHour: 8)

private func reminderBreakfasts(daysAgo: [Int]) -> [LoggedItem] {
    daysAgo.map { clock.item("a", .breakfast, daysAgo: $0, hour: 8) }
}

private typealias UsualRow = Row<(items: [LoggedItem], expected: Int?, reminder: Int?)>

private let usualMinuteRows: [UsualRow] = [
    .init("usual minute is the median of first logs per day", ([
        clock.item("a", .breakfast, daysAgo: 1, hour: 7),
        clock.item("b", .breakfast, daysAgo: 1, hour: 9),
        clock.item("a", .breakfast, daysAgo: 2, hour: 7, minute: 30),
        clock.item("a", .breakfast, daysAgo: 3, hour: 8),
        clock.item("a", .breakfast, daysAgo: 4, hour: 8, minute: 30),
        clock.item("a", .breakfast, daysAgo: 5, hour: 9),
        clock.item("c", .lunch, daysAgo: 1, hour: 13),
    ], 8 * 60, 8 * 60 + 30)),
    .init("three days are not enough", (reminderBreakfasts(daysAgo: [1, 2, 3]), nil, nil)),
    .init("four days are enough", (reminderBreakfasts(daysAgo: [1, 2, 3, 4]), 8 * 60, nil)),
]

@Test(arguments: usualMinuteRows)
private func usualMinuteFromFirstLogsPerDay(_ row: UsualRow) {
    let usual = ReminderModel.usualMinute(for: .breakfast, items: row.value.items, now: clock.now, calendar: clock.calendar)
    #expect(usual == row.value.expected)
    if let reminder = row.value.reminder, let usual {
        #expect(ReminderModel.reminderMinute(usual: usual) == reminder)
    }
}

private typealias PlanRow = Row<(
    usual: [MealSlot: Int], logged: Set<MealSlot>, count: Int, firstIdentifier: String?, perSlotDays: Int?, present: [String], absent: [String]
)>

private let planRows: [PlanRow] = [
    .init("one reminder per slot per day for seven days", ([.breakfast: 8 * 60, .lunch: 12 * 60, .dinner: 19 * 60, .snack: 15 * 60], [], 7 * 4,
                                                           "meal-breakfast-2026-12-16", 7, [], [])),
    .init("logged slot today is skipped but later days stay", ([.breakfast: 8 * 60, .lunch: 12 * 60], [.breakfast], 6 + 7, nil, nil,
                                                               ["meal-breakfast-2026-12-17", "meal-lunch-2026-12-16"], ["meal-breakfast-2026-12-16"])),
    .init("past times today are skipped", ([.breakfast: 7 * 60], [], 6, nil, nil, [], ["meal-breakfast-2026-12-16"])),
]

@Test(arguments: planRows)
private func reminderPlanSchedulesFutureSlots(_ row: PlanRow) {
    let value = row.value
    let planned = ReminderModel.plan(from: clock.now, usualMinutes: value.usual, loggedSlotsToday: value.logged, calendar: clock.calendar)

    #expect(planned.count == value.count)
    #expect(Set(planned.map(\.identifier)).count == planned.count)
    #expect(planned.allSatisfy { $0.fireDate > clock.now })
    if let first = value.firstIdentifier {
        #expect(planned.first?.identifier == first)
    }
    if let days = value.perSlotDays {
        for slot in value.usual.keys {
            #expect(planned.filter { $0.slot == slot }.count == days)
        }
    }
    #expect(value.present.allSatisfy { identifier in planned.contains { $0.identifier == identifier } })
    #expect(value.absent.allSatisfy { identifier in !planned.contains { $0.identifier == identifier } })
}

private func weightSeries(slopePerWeek: Double, startKg: Double = 80) -> [WeightPoint] {
    (0...20).map { index in
        WeightPoint(date: clock.at(daysAgo: 20 - index, hour: 7), kg: startKg + slopePerWeek / 7 * Double(index))
    }
}

private typealias ProposalRow = Row<(points: [WeightPoint], current: Int, goal: Double, expected: Int?, observed: Double?)>

private let proposalRows: [ProposalRow] = {
    let stalled = weightSeries(slopePerWeek: 0)
    let shortSpan = [10, 7, 4, 0].map { WeightPoint(date: clock.at(daysAgo: $0, hour: 7), kg: 80) }
    let fewPoints = [0, 10, 20].map { WeightPoint(date: clock.at(daysAgo: 20 - $0, hour: 7), kg: 80) }
    return [
        .init("stalled weight with loss goal proposes capped reduction", (stalled, 2000, -0.5, 1700, 0)),
        .init("energy floored at 1200", (stalled, 1300, -0.5, 1200, nil)),
        .init("delta is rounded to tens", (stalled, 2000, 0.25, 2280, nil)),
        .init("on-track weight proposes nothing", (weightSeries(slopePerWeek: -0.5), 2000, -0.5, nil, nil)),
        .init("small deviation within tolerance proposes nothing", (weightSeries(slopePerWeek: -0.4), 2000, -0.5, nil, nil)),
        .init("too few points propose nothing", (fewPoints, 2000, -0.5, nil, nil)),
        .init("too short a span proposes nothing", (shortSpan, 2000, -0.5, nil, nil)),
    ]
}()

@Test(arguments: proposalRows)
private func targetProposalsFollowWeightTrend(_ row: ProposalRow) throws {
    let value = row.value
    let proposal = AdaptiveTargetAdvisor.proposal(
        points: value.points, currentKcal: value.current, goalRateKgPerWeek: value.goal, now: clock.now, calendar: clock.calendar)
    guard let expected = value.expected else {
        #expect(proposal == nil)
        return
    }
    let result = try #require(proposal)
    #expect(result.currentKcal == value.current)
    #expect(result.proposedKcal == expected)
    #expect(result.goalRateKgPerWeek == value.goal)
    if let observed = value.observed {
        #expect(abs(result.observedRateKgPerWeek - observed) < 1e-9)
    }
}
