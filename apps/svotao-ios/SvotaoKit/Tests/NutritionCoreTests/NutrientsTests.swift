import Testing
@testable import NutritionCore

private let oats = Nutrients(
    kcal: 380, fat: 7, saturatedFat: 1.5, carbs: 66, sugars: 1, fiber: 10, protein: 13, salt: 0.01)

/// Compares every nutrient field, so optional-nil mismatches are caught too.
private func expectSame(_ a: Nutrients, _ b: Nutrients, tolerance: Double = 1e-9) {
    for key in NutrientKey.allCases {
        switch (a[key], b[key]) {
        case (nil, nil): break
        case let (x?, y?): #expect(abs(x - y) < tolerance, "\(key): \(x) != \(y)")
        default: Issue.record("\(key): nil mismatch")
        }
    }
}

@Test func scaledMultipliesKnownAndKeepsUnknownNil() {
    let half = oats.scaled(by: 0.5)
    #expect(half.kcal == 190)
    #expect(half.carbs == 33)
    #expect(half.saturatedFat == 0.75)

    let sparse = Nutrients(kcal: 100, fat: 1, carbs: 2, protein: 3)
    let doubled = sparse.scaled(by: 2)
    #expect(doubled.kj == nil)
    #expect(doubled.fiber == nil)
    #expect(doubled.protein == 6)
}

@Test func forAmountScalesFromPer100() {
    let portion = oats.forAmount(40)
    #expect(portion.kcal == 152)
    #expect(portion.fiber == 4)
    expectSame(oats.forAmount(100), oats)
}

@Test func totalTreatsUnknownOptionalsAsZero() {
    let a = Nutrients(kcal: 100, fat: 1, carbs: 10, protein: 2)
    let b = Nutrients(kcal: 50, fat: 2, saturatedFat: 1, carbs: 5, sugars: 3, protein: 1, salt: 0.5)
    let sum = Nutrients.total([a, b])
    #expect(sum.kcal == 150)
    #expect(sum.carbs == 15)
    #expect(sum.saturatedFat == 1)
    #expect(sum.sugars == 3)
    #expect(sum.salt == 0.5)
    #expect(sum.fiber == 0)
    #expect(sum.kj == 0)
}

@Test func plusKeepsOptionalUnknownWhenEitherSideIsUnknown() {
    let a = Nutrients(kcal: 100, fat: 1, carbs: 10, fiber: 3, protein: 2)
    let b = Nutrients(kcal: 50, fat: 1, carbs: 5, protein: 1)
    let sum = a + b
    #expect(sum.kcal == 150)
    #expect(sum.fiber == nil)
    #expect(sum.kj == nil)
}

@Test func kjToKcalUsesDivisorOf4184() {
    #expect(abs(Nutrients.kcal(fromKJ: 418.4) - 100) < 1e-9)
    #expect(Nutrients.kjPerKcal == 4.184)
}

@Test func subscriptReturnsEachField() {
    #expect(oats[.kcal] == 380)
    #expect(oats[.saturatedFat] == 1.5)
    #expect(oats[.kj] == nil)
    #expect(oats[.salt] == 0.01)
}
