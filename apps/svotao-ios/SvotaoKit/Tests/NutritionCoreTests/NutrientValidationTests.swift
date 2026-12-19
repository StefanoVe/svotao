import Testing
@testable import NutritionCore

private let coherent = Nutrients(
    kcal: 400, fat: 7, saturatedFat: 1.5, carbs: 66, sugars: 1, fiber: 10, protein: 13, salt: 0.01)

@Test func coherentFoodHasNoErrorsOrWarning() {
    let result = NutrientValidation.validate(coherent, basis: .per100g)
    #expect(result.errors.isEmpty)
    #expect(result.isValid)
    #expect(result.consistencyWarning == false)
}

@Test func negativeValueIsAnError() {
    var n = coherent
    n.fiber = -1
    let result = NutrientValidation.validate(n, basis: .per100g)
    #expect(result.errors == [.negativeValue(.fiber)])
    #expect(!result.isValid)
}

@Test func negativeEnergyIsAnError() {
    let n = Nutrients(kcal: -5, fat: 0, carbs: 0, protein: 0)
    #expect(NutrientValidation.validate(n, basis: .per100ml).errors == [.negativeValue(.kcal)])
}

@Test func macroAboveHundredIsAnError() {
    let n = Nutrients(kcal: 900, fat: 101, carbs: 0, protein: 0)
    let result = NutrientValidation.validate(n, basis: .per100g)
    #expect(result.errors.contains(.exceedsHundred(.fat)))
}

@Test func exactlyHundredIsAllowed() {
    let n = Nutrients(kcal: 900, fat: 100, carbs: 0, protein: 0)
    #expect(NutrientValidation.validate(n, basis: .per100g).errors.isEmpty)
}

@Test func energyAboveHundredIsNotAnError() {
    let n = Nutrients(kcal: 900, kj: 3766, fat: 100, carbs: 0, protein: 0)
    #expect(NutrientValidation.validate(n, basis: .per100g).errors.isEmpty)
}

@Test func eachLimitedFieldIsChecked() {
    let base = Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0)
    var n = base; n.protein = 101
    #expect(NutrientValidation.validate(n, basis: .per100g).errors == [.exceedsHundred(.protein)])
    n = base; n.salt = 150
    #expect(NutrientValidation.validate(n, basis: .per100g).errors == [.exceedsHundred(.salt)])
    n = base; n.fiber = 120
    #expect(NutrientValidation.validate(n, basis: .per100g).errors == [.exceedsHundred(.fiber)])
    n = base; n.carbs = 110
    #expect(NutrientValidation.validate(n, basis: .per100g).errors == [.exceedsHundred(.carbs)])
    n = base; n.sugars = 110
    #expect(NutrientValidation.validate(n, basis: .per100g).errors.contains(.exceedsHundred(.sugars)))
    n = base; n.saturatedFat = 105
    #expect(NutrientValidation.validate(n, basis: .per100g).errors.contains(.exceedsHundred(.saturatedFat)))
}

@Test func saturatedFatAboveFatIsAnError() {
    var n = coherent
    n.saturatedFat = 8
    let result = NutrientValidation.validate(n, basis: .per100g)
    #expect(result.errors == [.saturatedFatExceedsFat])
}

@Test func sugarsAboveCarbsIsAnError() {
    var n = coherent
    n.sugars = 67
    let result = NutrientValidation.validate(n, basis: .per100g)
    #expect(result.errors == [.sugarsExceedCarbs])
}

@Test func energyWarningAboveFifteenPercent() {
    var inside = coherent
    inside.kcal = 460
    #expect(NutrientValidation.validate(inside, basis: .per100g).consistencyWarning == false)

    var outside = coherent
    outside.kcal = 480
    let result = NutrientValidation.validate(outside, basis: .per100g)
    #expect(result.consistencyWarning == true)
    #expect(result.errors.isEmpty, "consistency is a warning, not an error")
}

@Test func energyWarningBelowFifteenPercent() {
    var low = coherent
    low.kcal = 340
    #expect(NutrientValidation.validate(low, basis: .per100g).consistencyWarning == true)

    var inside = coherent
    inside.kcal = 350
    #expect(NutrientValidation.validate(inside, basis: .per100g).consistencyWarning == false)
}

@Test func missingFiberCountsAsZeroInEnergyCheck() {
    let n = Nutrients(kcal: 80, fat: 2, carbs: 10, protein: 5)
    #expect(NutrientValidation.validate(n, basis: .per100g).consistencyWarning == false)
}

@Test func zeroKcalWarnsOnlyWhenComputedAboveFive() {
    let quiet = Nutrients(kcal: 0, fat: 0, carbs: 1, protein: 0)
    #expect(NutrientValidation.validate(quiet, basis: .per100ml).consistencyWarning == false)

    let loud = Nutrients(kcal: 0, fat: 0, carbs: 2, protein: 0)
    #expect(NutrientValidation.validate(loud, basis: .per100ml).consistencyWarning == true)
}

@Test func energyMismatchComparesKcalWithKj() {
    #expect(NutrientValidation.energyMismatch(kcal: 100, kj: 418.4) == false)
    #expect(NutrientValidation.energyMismatch(kcal: 100, kj: 500) == true)
    #expect(NutrientValidation.energyMismatch(kcal: 100, kj: 470) == false)
}

@Test func energyMismatchNeedsBothValues() {
    #expect(NutrientValidation.energyMismatch(kcal: nil, kj: 500) == false)
    #expect(NutrientValidation.energyMismatch(kcal: 100, kj: nil) == false)
}
