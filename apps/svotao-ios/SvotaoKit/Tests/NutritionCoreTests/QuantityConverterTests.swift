import Testing
@testable import NutritionCore

private let servingList = [Serving(label: "slice", grams: 30), Serving(label: "cup", grams: 240)]

private typealias QuantityRow = Row<(quantity: Double, unit: QuantityUnit, servingLabel: String?, servings: [Serving], expected: Double?)>

private let quantityRows: [QuantityRow] = [
    .init("grams pass through", (150, .g, nil, servingList, 150)),
    .init("millilitres pass through", (250, .ml, "cup", servingList, 250)),
    .init("serving resolves by cup label", (2, .serving, "cup", servingList, 480)),
    .init("serving resolves by slice label", (3, .serving, "slice", servingList, 90)),
    .init("missing label falls back to first serving", (2, .serving, nil, servingList, 60)),
    .init("unknown label falls back to first serving", (1, .serving, "bowl", servingList, 30)),
    .init("serving without any servings is nil", (1, .serving, nil, [], nil)),
]

@Test(arguments: quantityRows)
private func quantityConvertsToGrams(_ row: QuantityRow) {
    let value = row.value
    #expect(QuantityConverter.amount(quantity: value.quantity, unit: value.unit, servingLabel: value.servingLabel, servings: value.servings)
        == value.expected)
}
