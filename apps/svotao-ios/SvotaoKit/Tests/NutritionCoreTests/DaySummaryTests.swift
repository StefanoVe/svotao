import Foundation
import Testing
@testable import NutritionCore

private let today = date(2026, 12, 17, hour: 12)

private func snapshot(kcal: Double, fat: Double = 0, carbs: Double = 0, protein: Double = 0, saturatedFat: Double? = nil,
                      sugars: Double? = nil, fiber: Double? = nil, salt: Double? = nil) -> Nutrients {
    Nutrients(kcal: kcal, fat: fat, saturatedFat: saturatedFat, carbs: carbs, sugars: sugars, fiber: fiber, protein: protein, salt: salt)
}

private func targets(kcal: Int = 1600, protein: Int = 100, carbs: Int = 200, fat: Int = 50, water: Int = 2000) -> TargetValues {
    TargetValues(kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat, waterMl: water)
}

private func summary(_ snapshots: [Nutrients], target: TargetValues? = targets(), active: Double = 0, water: Int = 0) -> DaySummary {
    DaySummary.make(day: today, snapshots: snapshots, target: target, activeEnergyKcal: active, waterMl: water, calendar: utc)
}

private typealias MacroScenarioRow = Row<(
    snapshot: Nutrients, target: TargetValues, goal: @Sendable (DaySummary) -> MacroProgress, expected: ProgressState, ring: Double
)>

private let macroScenarios: [MacroScenarioRow] = [
    .init("kcal left after breakfast", (snapshot(kcal: 460), targets(), { $0.kcal }, .left(1140), 0.2875)),
    .init("protein left", (snapshot(kcal: 400, protein: 66), targets(), { $0.protein }, .left(34), 0.66)),
    .init("fat over", (snapshot(kcal: 500, fat: 54), targets(fat: 40), { $0.fat }, .over(14), 1.35)),
]

@Test(arguments: macroScenarios)
private func macroProgressMatchesUS1Scenarios(_ row: MacroScenarioRow) {
    let progress = row.value.goal(summary([row.value.snapshot], target: row.value.target))
    #expect(progress.state == row.value.expected)
    #expect(abs(progress.ringProgress - row.value.ring) < 1e-9)
}

private typealias MacroEdgeRow = Row<(
    goal: NutrientGoal, eaten: Double, target: Double?, expectedTarget: Double?, expected: ProgressState, ring: Double?, expectedEaten: Double?
)>

private let macroEdges: [MacroEdgeRow] = [
    .init("ring is capped at two", (.kcal, 12_500, 1600, 1600, .over(10_900), 2, nil)),
    .init("rounding keeps under at zero", (.protein, 100.4, 100, 100, .left(0), nil, nil)),
    .init("rounding shows over one", (.protein, 100.6, 100, 100, .over(1), nil, nil)),
    .init("missing target", (.carbs, 460.4, nil, nil, .noTarget(eaten: 460), 0, nil)),
    .init("zero target", (.fat, 20, 0, nil, .noTarget(eaten: 20), 0, nil)),
    .init("negative target", (.fat, 20, -5, nil, .noTarget(eaten: 20), 0, nil)),
    .init("negative eaten clamps to zero", (.fat, -3, 50, 50, .left(50), 0, 0)),
]

@Test(arguments: macroEdges)
private func macroProgressEdgeCases(_ row: MacroEdgeRow) {
    let value = row.value
    let progress = MacroProgress.make(goal: value.goal, eaten: value.eaten, target: value.target)
    #expect(progress.target == value.expectedTarget)
    #expect(progress.state == value.expected)
    if let ring = value.ring {
        #expect(abs(progress.ringProgress - ring) < 1e-9)
    }
    if let eaten = value.expectedEaten {
        #expect(progress.eaten == eaten)
    }
}

private typealias DayStatusRow = Row<(snapshots: [Nutrients], target: TargetValues?, active: Double, expectedBudget: Double?, expectedStatus: DayStatus)>

private let dayStatuses: [DayStatusRow] = [
    .init("no target set", ([snapshot(kcal: 460)], nil, 0, nil, .noTarget(eatenKcal: 460))),
    .init("zero kcal target gives no budget", ([snapshot(kcal: 460)], targets(kcal: 0), 300, nil, .noTarget(eatenKcal: 460))),
    .init("budget adds active energy", ([snapshot(kcal: 460)], targets(), 250.5, 1850.5, .left(Int((1850.5 - 460).rounded())))),
    .init("under target is left", ([snapshot(kcal: 1000)], targets(), 0, 1600, .left(600))),
    .init("over target is over", ([snapshot(kcal: 1700)], targets(), 0, 1600, .over(100))),
    .init("empty day is all left", ([], targets(), 0, 1600, .left(1600))),
]

@Test(arguments: dayStatuses)
private func budgetAndStatusFollowKcal(_ row: DayStatusRow) {
    let value = row.value
    let day = summary(value.snapshots, target: value.target, active: value.active)
    #expect(day.day == utc.startOfDay(for: today))
    #expect(day.budgetKcal == value.expectedBudget)
    #expect(day.kcal.target == value.expectedBudget)
    #expect(day.status == value.expectedStatus)
    #expect(day.entryCount == value.snapshots.count)
    #expect(day.hasEntries == !value.snapshots.isEmpty)
    #expect(day.totals.kcal == value.snapshots.reduce(0) { $0 + $1.kcal })
    if value.target == nil {
        #expect(day.protein.target == nil)
    }
}

private typealias StatedRow = Row<(snapshots: [Nutrients], expectedStated: Set<NutrientKey>, fiberTotal: Double)>

private let statedCases: [StatedRow] = [
    .init("only macros are stated", ([snapshot(kcal: 100, fat: 2, carbs: 10, protein: 3)], [.kcal, .fat, .carbs, .protein], 0)),
    .init("one stated entry makes the key stated", ([snapshot(kcal: 100, fiber: 3), snapshot(kcal: 100)], [.kcal, .fat, .carbs, .protein, .fiber], 3)),
]

@Test(arguments: statedCases)
private func statedNutrientsAndTotals(_ row: StatedRow) {
    let day = summary(row.value.snapshots)
    #expect(day.stated == row.value.expectedStated)
    #expect(day.totals.fiber == row.value.fiberTotal)
}

private typealias WaterRow = Row<(target: TargetValues?, water: Int, expectedTarget: Int, expectedMl: Int, expectedFill: Double)>

private let waterCases: [WaterRow] = [
    .init("no target defaults to two litres", (nil, 500, 2000, 500, 0.25)),
    .init("target comes from the target set", (targets(water: 2500), 1250, 2500, 1250, 0.5)),
    .init("fill is capped at one", (targets(), 5000, 2000, 5000, 1)),
    .init("zero target is safe and full", (targets(water: 0), 300, 0, 300, 1)),
    .init("zero water on zero target is empty", (targets(water: 0), 0, 0, 0, 0)),
    .init("negative water clamps to zero", (targets(), -40, 2000, 0, 0)),
]

@Test(arguments: waterCases)
private func waterTargetAndFill(_ row: WaterRow) {
    let day = summary([], target: row.value.target, water: row.value.water)
    #expect(day.waterTargetMl == row.value.expectedTarget)
    #expect(day.waterMl == row.value.expectedMl)
    #expect(day.waterFill == row.value.expectedFill)
}
