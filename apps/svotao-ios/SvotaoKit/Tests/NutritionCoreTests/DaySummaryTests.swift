import Foundation
import Testing
@testable import NutritionCore

/// Fixed UTC calendar so day boundaries are deterministic.
private let utc: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    return cal
}()

private let today = utc.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!

private func snapshot(
    kcal: Double, fat: Double = 0, carbs: Double = 0, protein: Double = 0,
    saturatedFat: Double? = nil, sugars: Double? = nil, fiber: Double? = nil, salt: Double? = nil
) -> Nutrients {
    Nutrients(
        kcal: kcal, fat: fat, saturatedFat: saturatedFat, carbs: carbs, sugars: sugars,
        fiber: fiber, protein: protein, salt: salt)
}

private func targets(
    kcal: Int = 1600, protein: Int = 100, carbs: Int = 200, fat: Int = 50, water: Int = 2000
) -> TargetValues {
    TargetValues(kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat, waterMl: water)
}

private func summary(
    _ snapshots: [Nutrients], target: TargetValues? = targets(), active: Double = 0, water: Int = 0
) -> DaySummary {
    DaySummary.make(
        day: today, snapshots: snapshots, target: target, activeEnergyKcal: active,
        waterMl: water, calendar: utc)
}

// MARK: - MacroProgress

/// US1-1: 460 eaten against 1600 leaves 1140, and the ring is at about 29%.
@Test func kcalLeftMatchesUS1Scenario() {
    let progress = summary([snapshot(kcal: 460)]).kcal
    #expect(progress.state == .left(1140))
    #expect(abs(progress.ringProgress - 0.2875) < 1e-9)
}

/// US1-2: protein 66 g against 100 g leaves 34 g.
@Test func proteinLeftMatchesUS1Scenario() {
    let protein = summary([snapshot(kcal: 400, protein: 66)]).protein
    #expect(protein.state == .left(34))
}

/// US1-3: fat 54 g against 40 g is 14 g over, and the ring is above full.
@Test func fatOverMatchesUS1Scenario() {
    let fat = summary([snapshot(kcal: 500, fat: 54)], target: targets(fat: 40)).fat
    #expect(fat.state == .over(14))
    #expect(fat.ringProgress > 1)
}

/// Edge case "very large": the ring is capped at 2 full laps.
@Test func ringProgressIsCappedAtTwo() {
    let progress = MacroProgress.make(goal: .kcal, eaten: 12_500, target: 1600)
    #expect(progress.ringProgress == 2)
    #expect(progress.state == .over(10_900))
}

/// The state compares the rounded values: 100.4 against 100 is left 0, never "0 over".
@Test func roundingBoundaryNeverShowsZeroOver() {
    let under = MacroProgress.make(goal: .protein, eaten: 100.4, target: 100)
    #expect(under.state == .left(0))

    let over = MacroProgress.make(goal: .protein, eaten: 100.6, target: 100)
    #expect(over.state == .over(1))
}

/// No target: `target` is nil, the ring is 0 and the state is `.noTarget(eaten:)`.
@Test func missingTargetGivesNoTargetState() {
    let none = MacroProgress.make(goal: .carbs, eaten: 460.4, target: nil)
    #expect(none.target == nil)
    #expect(none.ringProgress == 0)
    #expect(none.state == .noTarget(eaten: 460))
}

/// A target of zero or less is treated as no target, so nothing divides by zero.
@Test func zeroAndNegativeTargetsAreNoTarget() {
    for value in [0.0, -5.0] {
        let progress = MacroProgress.make(goal: .fat, eaten: 20, target: value)
        #expect(progress.target == nil)
        #expect(progress.ringProgress == 0)
        #expect(progress.state == .noTarget(eaten: 20))
    }
}

/// Negative eaten values clamp to 0.
@Test func negativeEatenClampsToZero() {
    let progress = MacroProgress.make(goal: .fat, eaten: -3, target: 50)
    #expect(progress.eaten == 0)
    #expect(progress.ringProgress == 0)
    #expect(progress.state == .left(50))
}

// MARK: - DaySummary

/// No TargetSet: no budget and no kcal target.
@Test func noTargetSetGivesNoBudget() {
    let day = summary([snapshot(kcal: 460)], target: nil)
    #expect(day.budgetKcal == nil)
    #expect(day.kcal.target == nil)
    #expect(day.protein.target == nil)
    #expect(day.status == .noTarget(eatenKcal: 460))
}

/// The budget is the kcal target plus active energy.
@Test func budgetAddsActiveEnergy() {
    let day = summary([snapshot(kcal: 460)], active: 250.5)
    #expect(day.budgetKcal == 1850.5)
    #expect(day.kcal.target == 1850.5)
    #expect(day.status == .left(Int((1850.5 - 460).rounded())))
}

/// A kcal target of zero gives no budget, even with active energy.
@Test func zeroKcalTargetGivesNoBudget() {
    let day = summary([snapshot(kcal: 460)], target: targets(kcal: 0), active: 300)
    #expect(day.budgetKcal == nil)
    #expect(day.status == .noTarget(eatenKcal: 460))
}

/// An empty day with a target shows the whole budget as left.
@Test func emptyDayWithTargetIsAllLeft() {
    let day = summary([])
    #expect(day.kcal.state == .left(1600))
    #expect(day.status == .left(1600))
    #expect(day.hasEntries == false)
    #expect(day.entryCount == 0)
}

/// Status follows the kcal state: left and over.
@Test func statusFollowsKcalState() {
    #expect(summary([snapshot(kcal: 1000)]).status == .left(600))
    #expect(summary([snapshot(kcal: 1700)]).status == .over(100))
}

/// Entry count and the day start are taken from the inputs.
@Test func entryCountAndDayStart() {
    let day = summary([snapshot(kcal: 10), snapshot(kcal: 20), snapshot(kcal: 30)])
    #expect(day.entryCount == 3)
    #expect(day.hasEntries)
    #expect(day.day == utc.startOfDay(for: today))
    #expect(day.totals.kcal == 60)
}

/// Stated flags: no entry states fibre, so it is not stated. Kcal, fat, carbs and protein are always stated.
@Test func unstatedNutrientIsNotInStatedSet() {
    let day = summary([snapshot(kcal: 100, fat: 2, carbs: 10, protein: 3)])
    #expect(!day.stated.contains(.fiber))
    #expect(!day.stated.contains(.salt))
    #expect(!day.stated.contains(.sugars))
    #expect(!day.stated.contains(.saturatedFat))
    #expect(day.stated.contains(.kcal))
    #expect(day.stated.contains(.fat))
    #expect(day.stated.contains(.carbs))
    #expect(day.stated.contains(.protein))
}

/// One stated entry makes the key stated; the total counts the unknown entries as 0.
@Test func oneStatedEntryMakesKeyStated() {
    let day = summary([
        snapshot(kcal: 100, fiber: 3),
        snapshot(kcal: 100),
    ])
    #expect(day.stated.contains(.fiber))
    #expect(!day.stated.contains(.salt))
    #expect(day.totals.fiber == 3)
}

// MARK: - Water

/// Without a TargetSet, the water target is the 2000 ml default.
@Test func waterTargetDefaultsToTwoLitres() {
    let day = summary([], target: nil, water: 500)
    #expect(day.waterTargetMl == 2000)
    #expect(day.waterMl == 500)
    #expect(day.waterFill == 0.25)
}

/// The water target comes from the TargetSet.
@Test func waterTargetComesFromTargetSet() {
    let day = summary([], target: targets(water: 2500), water: 1250)
    #expect(day.waterTargetMl == 2500)
    #expect(day.waterFill == 0.5)
}

/// The fill caps at 1 and never divides by zero.
@Test func waterFillIsCappedAndSafe() {
    let over = summary([], water: 5000)
    #expect(over.waterFill == 1)

    let zeroTarget = summary([], target: targets(water: 0), water: 300)
    #expect(zeroTarget.waterTargetMl == 0)
    #expect(zeroTarget.waterFill == 1)

    let zeroWater = summary([], target: targets(water: 0), water: 0)
    #expect(zeroWater.waterFill == 0)
}

/// Negative water inputs clamp to 0.
@Test func negativeWaterClampsToZero() {
    let day = summary([], water: -40)
    #expect(day.waterMl == 0)
    #expect(day.waterFill == 0)
}
