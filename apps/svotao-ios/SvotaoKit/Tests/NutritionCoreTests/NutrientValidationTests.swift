import Testing
@testable import NutritionCore

private let coherent = Nutrients(kcal: 400, fat: 7, saturatedFat: 1.5, carbs: 66, sugars: 1, fiber: 10, protein: 13, salt: 0.01)
private let blank = Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0)

private func edited(_ base: Nutrients = blank, _ change: (inout Nutrients) -> Void) -> Nutrients {
    var copy = base
    change(&copy)
    return copy
}

private func sameIssues(_ actual: [ValidationIssue], _ expected: [ValidationIssue]) -> Bool {
    actual.count == expected.count && expected.allSatisfy { actual.contains($0) }
}

private typealias ErrorRow = Row<(nutrients: Nutrients, basis: Basis, errors: [ValidationIssue])>

private let validationErrorRows: [ErrorRow] = [
    .init("coherent food is valid", (coherent, .per100g, [])),
    .init("negative value is an error", (edited(coherent) { $0.fiber = -1 }, .per100g, [.negativeValue(.fiber)])),
    .init("negative energy is an error", (Nutrients(kcal: -5, fat: 0, carbs: 0, protein: 0), .per100ml, [.negativeValue(.kcal)])),
    .init("macro above hundred is an error", (Nutrients(kcal: 900, fat: 101, carbs: 0, protein: 0), .per100g, [.exceedsHundred(.fat)])),
    .init("exactly hundred is allowed", (Nutrients(kcal: 900, fat: 100, carbs: 0, protein: 0), .per100g, [])),
    .init("energy above hundred is not an error", (Nutrients(kcal: 900, kj: 3766, fat: 100, carbs: 0, protein: 0), .per100g, [])),
    .init("protein limit", (edited { $0.protein = 101 }, .per100g, [.exceedsHundred(.protein)])),
    .init("salt limit", (edited { $0.salt = 150 }, .per100g, [.exceedsHundred(.salt)])),
    .init("fiber limit", (edited { $0.fiber = 120 }, .per100g, [.exceedsHundred(.fiber)])),
    .init("carbs limit", (edited { $0.carbs = 110 }, .per100g, [.exceedsHundred(.carbs)])),
    .init("sugars limit also exceeds carbs", (edited { $0.sugars = 110 }, .per100g, [.exceedsHundred(.sugars), .sugarsExceedCarbs])),
    .init("saturated fat limit also exceeds fat", (edited { $0.saturatedFat = 105 }, .per100g, [.exceedsHundred(.saturatedFat), .saturatedFatExceedsFat])),
    .init("saturated fat above fat", (edited(coherent) { $0.saturatedFat = 8 }, .per100g, [.saturatedFatExceedsFat])),
    .init("sugars above carbs", (edited(coherent) { $0.sugars = 67 }, .per100g, [.sugarsExceedCarbs])),
]

@Test(arguments: validationErrorRows)
private func nutrientErrorRules(_ row: ErrorRow) {
    let result = NutrientValidation.validate(row.value.nutrients, basis: row.value.basis)
    #expect(sameIssues(result.errors, row.value.errors))
    #expect(result.isValid == row.value.errors.isEmpty)
}

private typealias ConsistencyRow = Row<(nutrients: Nutrients, basis: Basis, warning: Bool)>

private let consistencyRows: [ConsistencyRow] = [
    .init("coherent food has no warning", (coherent, .per100g, false)),
    .init("energy inside fifteen percent", (edited(coherent) { $0.kcal = 460 }, .per100g, false)),
    .init("energy above fifteen percent warns", (edited(coherent) { $0.kcal = 480 }, .per100g, true)),
    .init("energy below fifteen percent warns", (edited(coherent) { $0.kcal = 340 }, .per100g, true)),
    .init("energy at the lower edge is quiet", (edited(coherent) { $0.kcal = 350 }, .per100g, false)),
    .init("missing fiber counts as zero", (Nutrients(kcal: 80, fat: 2, carbs: 10, protein: 5), .per100g, false)),
    .init("zero kcal quiet under five", (Nutrients(kcal: 0, fat: 0, carbs: 1, protein: 0), .per100ml, false)),
    .init("zero kcal warns above five", (Nutrients(kcal: 0, fat: 0, carbs: 2, protein: 0), .per100ml, true)),
]

@Test(arguments: consistencyRows)
private func energyConsistencyIsWarningNotError(_ row: ConsistencyRow) {
    let result = NutrientValidation.validate(row.value.nutrients, basis: row.value.basis)
    #expect(result.consistencyWarning == row.value.warning)
    #expect(result.errors.isEmpty, "consistency is a warning, not an error")
}

private typealias EnergyRow = Row<(kcal: Double?, kj: Double?, mismatch: Bool)>

private let energyMismatchRows: [EnergyRow] = [
    .init("kcal and kJ agree", (100, 418.4, false)),
    .init("kcal and kJ disagree", (100, 500, true)),
    .init("small difference tolerated", (100, 470, false)),
    .init("missing kcal needs both values", (nil, 500, false)),
    .init("missing kJ needs both values", (100, nil, false)),
]

@Test(arguments: energyMismatchRows)
private func energyMismatchComparesKcalWithKj(_ row: EnergyRow) {
    #expect(NutrientValidation.energyMismatch(kcal: row.value.kcal, kj: row.value.kj) == row.value.mismatch)
}
