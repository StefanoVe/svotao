import Foundation
import Testing
@testable import NutritionCore

/// Fixed UTC calendar and reference date so age is deterministic.
private let utc: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    return cal
}()

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    utc.date(from: DateComponents(year: year, month: month, day: day))!
}

/// 2026-06-15: a person born 1996-01-01 is 30.
private let now = date(2026, 6, 15)
private let thirtyYearsOld = date(1996, 1, 1)

private func input(
    sex: Sex = .male, heightCm: Double = 180, weightKg: Double = 80,
    activity: ActivityLevel = .sedentary, goal: Goal = .maintain, rate: Double = 0
) -> TargetInput {
    TargetInput(
        sex: sex, birthDate: thirtyYearsOld, heightCm: heightCm, weightKg: weightKg,
        activityLevel: activity, goal: goal, weeklyRateKg: rate)
}

@Test func ageIsComputedFromBirthDate() {
    #expect(TargetCalculator.age(birthDate: thirtyYearsOld, now: now, calendar: utc) == 30)
    // Birthday not yet reached this year.
    #expect(TargetCalculator.age(birthDate: date(1996, 7, 1), now: now, calendar: utc) == 29)
}

@Test func bmrMaleReferenceValue() {
    let bmr = TargetCalculator.bmr(
        sex: .male, weightKg: 80, heightCm: 180, birthDate: thirtyYearsOld, now: now, calendar: utc)
    #expect(bmr == 1780)
}

@Test func bmrFemaleReferenceValue() {
    let bmr = TargetCalculator.bmr(
        sex: .female, weightKg: 60, heightCm: 165, birthDate: thirtyYearsOld, now: now, calendar: utc)
    #expect(bmr == 1320.25)
}

@Test func activityFactorsMatchDataModel() {
    #expect(ActivityLevel.sedentary.factor == 1.2)
    #expect(ActivityLevel.light.factor == 1.375)
    #expect(ActivityLevel.moderate.factor == 1.55)
    #expect(ActivityLevel.active.factor == 1.725)
    #expect(ActivityLevel.veryActive.factor == 1.9)
}

@Test func maintainUsesTdeeWithoutDelta() {
    let t = TargetCalculator.compute(input(activity: .moderate), now: now, calendar: utc)
    #expect(t.bmr == 1780)
    #expect(abs(t.tdee - 1780 * 1.55) < 1e-9)
    #expect(t.kcal == 2759)
    #expect(t.flooredAt1200 == false)
}

@Test func loseSubtractsWeeklyRateDelta() {
    // 0.5 kg/week → 0.5 × 7700 / 7 = 550 kcal/day.
    let maintain = TargetCalculator.compute(input(activity: .sedentary), now: now, calendar: utc)
    let lose = TargetCalculator.compute(
        input(activity: .sedentary, goal: .lose, rate: 0.5), now: now, calendar: utc)
    #expect(maintain.kcal - lose.kcal == 550)
    #expect(lose.kcal == 2136 - 550)
}

@Test func gainAddsWeeklyRateDelta() {
    let maintain = TargetCalculator.compute(input(activity: .sedentary), now: now, calendar: utc)
    let gain = TargetCalculator.compute(
        input(activity: .sedentary, goal: .gain, rate: 0.5), now: now, calendar: utc)
    #expect(gain.kcal - maintain.kcal == 550)
}

@Test func energyIsFlooredAt1200() {
    // Small sedentary woman, aggressive loss: raw target is well below 1200.
    let t = TargetCalculator.compute(
        input(sex: .female, heightCm: 150, weightKg: 50, activity: .sedentary, goal: .lose, rate: 1.0),
        now: now, calendar: utc)
    #expect(t.kcal == 1200)
    #expect(t.flooredAt1200 == true)
}

@Test func proteinDependsOnGoal() {
    let lose = TargetCalculator.compute(input(goal: .lose, rate: 0.5), now: now, calendar: utc)
    #expect(lose.proteinG == 128)   // 1.6 g/kg × 80
    let maintain = TargetCalculator.compute(input(), now: now, calendar: utc)
    #expect(maintain.proteinG == 96) // 1.2 g/kg × 80
}

@Test func fatIsThirtyPercentOfKcalAndCarbsFillTheRest() {
    let t = TargetCalculator.compute(input(activity: .moderate), now: now, calendar: utc)
    #expect(t.fatG == Int((Double(t.kcal) * 0.3 / 9).rounded()))
    #expect(t.carbsG == Int((Double(t.kcal - 4 * t.proteinG - 9 * t.fatG) / 4).rounded()))
}

@Test func computedMacrosAreConsistent() {
    let targets = [
        TargetCalculator.compute(input(), now: now, calendar: utc),
        TargetCalculator.compute(input(activity: .veryActive, goal: .gain, rate: 1.0), now: now, calendar: utc),
        TargetCalculator.compute(
            input(sex: .female, heightCm: 150, weightKg: 50, goal: .lose, rate: 1.0), now: now, calendar: utc),
    ]
    for t in targets {
        #expect(TargetCalculator.macrosAreConsistent(
            kcal: t.kcal, proteinG: t.proteinG, carbsG: t.carbsG, fatG: t.fatG))
    }
}

@Test func macroConsistencyFivepercentBoundary() {
    // 4·100 + 4·100 + 9·50 = 1250 vs kcal 1200: 50 / 1200 ≈ 4.2%, inside.
    #expect(TargetCalculator.macrosAreConsistent(kcal: 1200, proteinG: 100, carbsG: 100, fatG: 50))
    // 1250 vs kcal 1100: ≈ 13.6%, outside.
    #expect(!TargetCalculator.macrosAreConsistent(kcal: 1100, proteinG: 100, carbsG: 100, fatG: 50))
}
