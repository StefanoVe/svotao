import Testing
@testable import NutritionCore

private let oats = Nutrients(kcal: 380, fat: 7, saturatedFat: 1.5, carbs: 66, sugars: 1, fiber: 10, protein: 13, salt: 0.01)

private typealias PortionRow = Row<(factor: Double, kcal: Double, fiber: Double, portion: @Sendable (Nutrients) -> Nutrients)>

private let portionRows: [PortionRow] = [
    .init("scaled by half", (0.5, 190, 5, { $0.scaled(by: 0.5) })),
    .init("forAmount 40 g", (0.4, 152, 4, { $0.forAmount(40) })),
    .init("forAmount 100 g is the same food", (1, 380, 10, { $0.forAmount(100) })),
]

@Test(arguments: portionRows)
private func portionsScaleFromPer100(_ row: PortionRow) {
    let result = row.value.portion(oats)
    #expect(abs(result.kcal - row.value.kcal) < 1e-9)
    #expect(abs(result.fiber! - row.value.fiber) < 1e-9)
    expectSame(result, oats.scaled(by: row.value.factor))
}

@Test func sumsKeepUnknownAndAccessorsReadFields() {
    let sparse = Nutrients(kcal: 100, fat: 1, carbs: 2, protein: 3)
    #expect([sparse.scaled(by: 2).kj, sparse.scaled(by: 2).fiber] == [nil, nil])
    #expect(sparse.scaled(by: 2).protein == 6)

    let a = Nutrients(kcal: 100, fat: 1, carbs: 10, protein: 2)
    let b = Nutrients(kcal: 50, fat: 2, saturatedFat: 1, carbs: 5, sugars: 3, protein: 1, salt: 0.5)
    let total = Nutrients.total([a, b])
    #expect([total.kcal, total.carbs, total.saturatedFat, total.sugars, total.salt, total.fiber, total.kj] == [150, 15, 1, 3, 0.5, 0, 0])

    let withFiber = Nutrients(kcal: 100, fat: 1, carbs: 10, fiber: 3, protein: 2)
    let plusSum = withFiber + Nutrients(kcal: 50, fat: 1, carbs: 5, protein: 1)
    #expect(plusSum.kcal == 150)
    #expect([plusSum.fiber, plusSum.kj] == [nil, nil])

    #expect(abs(Nutrients.kcal(fromKJ: 418.4) - 100) < 1e-9)
    #expect(Nutrients.kjPerKcal == 4.184)
    #expect([oats[.kcal], oats[.saturatedFat], oats[.kj], oats[.salt]] == [380, 1.5, nil, 0.01])
}
