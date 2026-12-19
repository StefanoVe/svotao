import Foundation
import Testing
@testable import NutritionCore

private let now = date(2026, 6, 15)
private let thirtyYearsOld = date(1996, 1, 1)

private func input(
    sex: Sex = .male, heightCm: Double = 180, weightKg: Double = 80,
    activity: ActivityLevel = .sedentary, goal: Goal = .maintain, rate: Double = 0
) -> TargetInput {
    TargetInput(sex: sex, birthDate: thirtyYearsOld, heightCm: heightCm, weightKg: weightKg, activityLevel: activity,
                goal: goal, weeklyRateKg: rate)
}

private func age(_ birth: Date) -> Double {
    Double(TargetCalculator.age(birthDate: birth, now: now, calendar: utc))
}

private func bmr(_ sex: Sex, _ kg: Double, _ cm: Double) -> Double {
    TargetCalculator.bmr(sex: sex, weightKg: kg, heightCm: cm, birthDate: thirtyYearsOld, now: now, calendar: utc)
}

private typealias ReferenceRow = Row<(measure: @Sendable () -> Double, expected: Double)>

private let referenceRows: [ReferenceRow] = [
    .init("age from birth date", ({ age(thirtyYearsOld) }, 30)),
    .init("age before birthday this year", ({ age(date(1996, 7, 1)) }, 29)),
    .init("male BMR reference", ({ bmr(.male, 80, 180) }, 1780)),
    .init("female BMR reference", ({ bmr(.female, 60, 165) }, 1320.25)),
]

@Test(arguments: referenceRows)
private func ageAndBmrReferenceValues(_ row: ReferenceRow) {
    #expect(row.value.measure() == row.value.expected)
}

private typealias ActivityRow = Row<(level: ActivityLevel, factor: Double)>

private let activityRows: [ActivityRow] = [
    .init("sedentary", (.sedentary, 1.2)),
    .init("light", (.light, 1.375)),
    .init("moderate", (.moderate, 1.55)),
    .init("active", (.active, 1.725)),
    .init("very active", (.veryActive, 1.9)),
]

@Test(arguments: activityRows)
private func activityFactorsMatchDataModel(_ row: ActivityRow) {
    #expect(row.value.level.factor == row.value.factor)
}

private typealias TargetRow = Row<(input: TargetInput, kcal: Int?, bmr: Double?, proteinG: Int?, flooredAt1200: Bool?)>

private let targetRows: [TargetRow] = [
    .init("maintain uses TDEE without delta", (input(activity: .moderate), 2759, 1780, 96, false)),
    .init("lose subtracts weekly rate delta", (input(goal: .lose, rate: 0.5), 1586, 1780, 128, false)),
    .init("gain adds weekly rate delta", (input(goal: .gain, rate: 0.5), 2686, 1780, nil, false)),
    .init("energy floored at 1200", (input(sex: .female, heightCm: 150, weightKg: 50, goal: .lose, rate: 1.0), 1200, nil, nil, true)),
    .init("very active gain stays consistent", (input(activity: .veryActive, goal: .gain, rate: 1.0), nil, nil, nil, nil)),
]

@Test(arguments: targetRows)
private func computedTargetsFollowGoalAndStayConsistent(_ row: TargetRow) {
    let value = row.value
    let t = TargetCalculator.compute(value.input, now: now, calendar: utc)
    if let kcal = value.kcal {
        #expect(t.kcal == kcal)
    }
    if let bmr = value.bmr {
        #expect(t.bmr == bmr)
    }
    if let proteinG = value.proteinG {
        #expect(t.proteinG == proteinG)
    }
    if let floored = value.flooredAt1200 {
        #expect(t.flooredAt1200 == floored)
    }
    #expect(t.fatG == Int((Double(t.kcal) * 0.3 / 9).rounded()))
    #expect(t.carbsG == Int((Double(t.kcal - 4 * t.proteinG - 9 * t.fatG) / 4).rounded()))
    #expect(TargetCalculator.macrosAreConsistent(kcal: t.kcal, proteinG: t.proteinG, carbsG: t.carbsG, fatG: t.fatG))
}

private typealias MacroBoundaryRow = Row<(kcal: Int, carbsG: Int, expected: Bool)>

private let macroBoundaryRows: [MacroBoundaryRow] = [
    .init("exactly within five percent", (1200, 100, true)),
    .init("outside five percent", (1100, 100, false)),
]

@Test(arguments: macroBoundaryRows)
private func macroConsistencyFivePercentBoundary(_ row: MacroBoundaryRow) {
    #expect(TargetCalculator.macrosAreConsistent(kcal: row.value.kcal, proteinG: 100, carbsG: row.value.carbsG, fatG: 50) == row.value.expected)
}
