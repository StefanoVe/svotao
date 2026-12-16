import Testing
@testable import NutritionCore

private func ingredient(kcal: Double, fat: Double, carbs: Double, protein: Double, grams: Double) -> RecipeIngredientValue {
    RecipeIngredientValue(
        nutrientsPer100: Nutrients(kcal: kcal, fat: fat, carbs: carbs, protein: protein),
        grams: grams)
}

private let fourIngredients = [
    ingredient(kcal: 380, fat: 7, carbs: 66, protein: 13, grams: 90),   // oats
    ingredient(kcal: 60, fat: 0.2, carbs: 12, protein: 0.5, grams: 200), // milk-ish
    ingredient(kcal: 52, fat: 0.2, carbs: 14, protein: 0.3, grams: 120), // apple
    ingredient(kcal: 600, fat: 60, carbs: 0, protein: 5, grams: 15),    // butter
]

private func expectClose(_ a: Nutrients, _ b: Nutrients) {
    for key in NutrientKey.allCases {
        switch (a[key], b[key]) {
        case (nil, nil): break
        case let (x?, y?): #expect(abs(x - y) < 1e-9, "\(key): \(x) != \(y)")
        default: Issue.record("\(key): nil mismatch")
        }
    }
}

@Test func totalSumsIngredientsByAmount() {
    let total = RecipeMath.total(fourIngredients)
    #expect(abs(total.kcal - (380 * 0.9 + 60 * 2 + 52 * 1.2 + 600 * 0.15)) < 1e-9)
    #expect(abs(total.fat - (7 * 0.9 + 0.2 * 2 + 0.2 * 1.2 + 60 * 0.15)) < 1e-9)
}

/// US4-3: the per-serving value is the recipe total divided by the number of servings.
@Test func perServingIsTotalDividedByServings() {
    let total = RecipeMath.total(fourIngredients)
    let perServing = RecipeMath.perServing(fourIngredients, servings: 3)
    expectClose(perServing, total.scaled(by: 1.0 / 3.0))
    #expect(abs(perServing.kcal - total.kcal / 3) < 1e-9)
}

@Test func perServingWithOneServingEqualsTotal() {
    expectClose(RecipeMath.perServing(fourIngredients, servings: 1), RecipeMath.total(fourIngredients))
}

@Test func per100gUsesIngredientGramsWhenNoCookedWeight() {
    let grams = 90.0 + 200 + 120 + 15
    let per100 = RecipeMath.per100g(fourIngredients, cookedWeightG: nil)
    #expect(abs(per100.kcal - RecipeMath.total(fourIngredients).kcal * 100 / grams) < 1e-9)
}

@Test func per100gUsesCookedWeightWhenGiven() {
    let per100 = RecipeMath.per100g(fourIngredients, cookedWeightG: 500)
    #expect(abs(per100.kcal - RecipeMath.total(fourIngredients).kcal * 100 / 500) < 1e-9)
}

@Test func per100gWithZeroWeightIsZero() {
    #expect(RecipeMath.per100g([], cookedWeightG: nil) == .zero)
}
