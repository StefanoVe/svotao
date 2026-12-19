import Testing
@testable import NutritionCore

private func ingredient(kcal: Double, fat: Double, carbs: Double, protein: Double, grams: Double) -> RecipeIngredientValue {
    RecipeIngredientValue(nutrientsPer100: Nutrients(kcal: kcal, fat: fat, carbs: carbs, protein: protein), grams: grams)
}

private let fourIngredients = [
    ingredient(kcal: 380, fat: 7, carbs: 66, protein: 13, grams: 90),
    ingredient(kcal: 60, fat: 0.2, carbs: 12, protein: 0.5, grams: 200),
    ingredient(kcal: 52, fat: 0.2, carbs: 14, protein: 0.3, grams: 120),
    ingredient(kcal: 600, fat: 60, carbs: 0, protein: 5, grams: 15),
]

@Test(arguments: [Row("three servings divide the total", 3), Row("one serving equals the total", 1)])
private func totalSumsIngredientsAndPerServingDivides(_ row: Row<Int>) {
    let total = RecipeMath.total(fourIngredients)
    #expect(abs(total.kcal - (380 * 0.9 + 60 * 2 + 52 * 1.2 + 600 * 0.15)) < 1e-9)
    #expect(abs(total.fat - (7 * 0.9 + 0.2 * 2 + 0.2 * 1.2 + 60 * 0.15)) < 1e-9)

    let perServing = RecipeMath.perServing(fourIngredients, servings: row.value)
    expectSame(perServing, total.scaled(by: 1.0 / Double(row.value)))
    #expect(abs(perServing.kcal - total.kcal / Double(row.value)) < 1e-9)
}

private typealias Per100Row = Row<(ingredients: [RecipeIngredientValue], cookedWeight: Double?, expectedKcal: Double)>

private let per100Rows: [Per100Row] = [
    .init("uses ingredient grams without a cooked weight", (fourIngredients, nil, RecipeMath.total(fourIngredients).kcal * 100 / 425)),
    .init("uses the cooked weight when given", (fourIngredients, 500, RecipeMath.total(fourIngredients).kcal * 100 / 500)),
    .init("zero weight is zero", ([], nil, 0)),
]

@Test(arguments: per100Rows)
private func per100gScalesToHundredGrams(_ row: Per100Row) {
    let per100 = RecipeMath.per100g(row.value.ingredients, cookedWeightG: row.value.cookedWeight)
    #expect(abs(per100.kcal - row.value.expectedKcal) < 1e-9)
    if row.value.ingredients.isEmpty {
        #expect(per100 == .zero)
    }
}
