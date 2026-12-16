import Testing
@testable import NutritionCore

private let servings = [
    Serving(label: "slice", grams: 30),
    Serving(label: "cup", grams: 240),
]

@Test func gramsAndMillilitresPassThrough() {
    #expect(QuantityConverter.amount(quantity: 150, unit: .g, servingLabel: nil, servings: servings) == 150)
    #expect(QuantityConverter.amount(quantity: 250, unit: .ml, servingLabel: "cup", servings: servings) == 250)
}

@Test func servingResolvesByLabel() {
    #expect(QuantityConverter.amount(quantity: 2, unit: .serving, servingLabel: "cup", servings: servings) == 480)
    #expect(QuantityConverter.amount(quantity: 3, unit: .serving, servingLabel: "slice", servings: servings) == 90)
}

@Test func servingFallsBackToFirstWhenLabelMissingOrUnknown() {
    #expect(QuantityConverter.amount(quantity: 2, unit: .serving, servingLabel: nil, servings: servings) == 60)
    #expect(QuantityConverter.amount(quantity: 1, unit: .serving, servingLabel: "bowl", servings: servings) == 30)
}

@Test func servingWithoutAnyServingsIsNil() {
    #expect(QuantityConverter.amount(quantity: 1, unit: .serving, servingLabel: nil, servings: []) == nil)
}
