import Foundation
import Testing
@testable import NutritionCore

private let fatSlot = WidgetRings.slots.first { $0.goal == .fat }!
private let fatArcLength = fatSlot.arcLength

private typealias RingFillRow = Row<(eaten: Double, target: Double?, expected: RingFill)>

private let ringFillRows: [RingFillRow] = [
    .init("zero eaten", (0, 50, .empty)),
    .init("no target", (20, nil, .empty)),
    .init("0.1% keeps the minimum arc", (0.05, 50, .partial(2.5 / fatArcLength))),
    .init("50%", (25, 50, .partial(0.5))),
    .init("99.6% that still has 1 left keeps the open end", (249, 250, .partial(1 - 2 / fatArcLength))),
    .init("rounded equal is full", (99.6, 100, .full)),
    .init("100%", (50, 50, .full)),
    .init("1 over keeps the minimum groove", (51, 50, .lapped(excess: 5 / fatArcLength))),
    .init("130%", (65, 50, .lapped(excess: 0.3))),
    .init("200%", (100, 50, .lapped(excess: 1))),
    .init("900% is capped at 200%", (450, 50, .lapped(excess: 1))),
]

private func sameFill(_ actual: RingFill, _ expected: RingFill) -> Bool {
    switch (actual, expected) {
    case (.empty, .empty), (.full, .full): true
    case let (.partial(x), .partial(y)): abs(x - y) < 1e-9
    case let (.lapped(x), .lapped(y)): abs(x - y) < 1e-9
    default: false
    }
}

@Test(arguments: ringFillRows)
private func ringFillFollowsProgress(_ row: RingFillRow) {
    let progress = MacroProgress.make(goal: .fat, eaten: row.value.eaten, target: row.value.target)
    #expect(sameFill(fatSlot.fill(for: progress), row.value.expected))
}

private typealias CalorieCaptionRow = Row<(eaten: Double, target: Double?, expected: String)>

private let calorieCaptionRows: [CalorieCaptionRow] = [
    .init("500 of 2000 leaves 1500", (500, 2000, "1500")),
    .init("2000 of 2000 leaves 0", (2000, 2000, "0")),
    .init("2300 of 2000 is over by 300", (2300, 2000, "+300")),
    .init("500 with no target shows eaten", (500, nil, "500")),
]

@Test(arguments: calorieCaptionRows)
private func calorieCaptionShowsRemainingOrOver(_ row: CalorieCaptionRow) {
    let progress = MacroProgress.make(goal: .kcal, eaten: row.value.eaten, target: row.value.target)
    #expect(WidgetRings.calorieCaption(for: progress) == row.value.expected)
}
