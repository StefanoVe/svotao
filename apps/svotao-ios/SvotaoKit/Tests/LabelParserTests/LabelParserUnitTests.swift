import Foundation
import NutritionCore
import Testing
@testable import LabelParser

private func line(_ text: String, x: Double, y: Double, width: Double = 0.18, height: Double = 0.04) -> OCRLine {
    OCRLine(text: text, box: BoundingBox(x: x, y: y, width: width, height: height), confidence: 0.9)
}

private func header(_ text: String, x: Double = 0.6) -> OCRLine {
    line(text, x: x, y: 0.04)
}

private func labelRow(_ name: String, _ value: String, _ y: Double) -> [OCRLine] {
    [line(name, x: 0.05, y: y), line(value, x: 0.6, y: y)]
}

private func tableRow(_ name: String, _ y: Double, _ values: (String, Double)...) -> [OCRLine] {
    [line(name, x: 0.05, y: y)] + values.map { line($0.0, x: $0.1, y: y) }
}

private typealias EnergyRow = Row<(lines: [OCRLine], values: [NutrientKey: Double], lowerKcalConfidence: Bool)>

private let energyLineRows: [EnergyRow] = [
    .init("energy pair on one line", ([line("Energia 1550 kJ / 370 kcal", x: 0.05, y: 0.12, width: 0.7)], [.kcal: 370, .kj: 1550], false)),
    .init("units in the name apply to unitless numbers",
          ([line("Energia kJ/kcal", x: 0.05, y: 0.12), line("1550/370", x: 0.6, y: 0.12)], [.kj: 1550, .kcal: 370], false)),
    .init("comma decimals and thousands separator",
          (labelRow("Energia", "1.550 kJ / 370 kcal", 0.12) + labelRow("Grassi", "12,5 g", 0.18) + labelRow("Proteine", "8.0 g", 0.24),
           [.kj: 1550, .fat: 12.5, .protein: 8.0], false)),
    .init("kJ only derives kcal with lower confidence",
          ([header("per 100 g"), line("Energia", x: 0.05, y: 0.12), line("1550 kJ", x: 0.6, y: 0.12)], [.kcal: 1550 / 4.184, .kj: 1550], true)),
]

@Test(arguments: energyLineRows)
private func energyLineFormatsParse(_ row: EnergyRow) {
    let parsed = LabelParser.parse(row.value.lines)
    for (key, value) in row.value.values {
        #expect(abs((parsed.values[key] ?? .nan) - value) < 0.001, "\(key)")
    }
    if row.value.lowerKcalConfidence {
        #expect((parsed.confidence[.kcal] ?? 1) < (parsed.confidence[.kj] ?? 0))
    }
}

private typealias ColumnRow = Row<(
    lines: [OCRLine], values: [NutrientKey: Double], basis: Basis?, noPerServing: Bool, absentPerServing: [NutrientKey], servingGrams: Double?
)>

private let columnRuleRows: [ColumnRow] = [
    .init("ml header sets basis", ([line("per 100 ml", x: 0.6, y: 0.04)] + labelRow("Energia", "43 kcal", 0.12), [.kcal: 43], .per100ml, false, [], nil)),
    .init("percent column is ignored",
          ([header("per 100 g"), header("% RI", x: 0.8)] + labelRow("Grassi", "12,5 g", 0.18) + [line("18%", x: 0.8, y: 0.18)],
           [.fat: 12.5], nil, true, [], nil)),
    .init("name and values on one line use order for columns",
          ([header("per 100 g"), header("per porzione (30 g)", x: 0.8), line("Grassi 12,5 g 3,8 g", x: 0.05, y: 0.18, width: 0.9)],
           [.fat: 12.5], nil, false, [.fat], 30)),
    .init("value on a separate line of the same row",
          ([header("per 100 g"), line("Grassi", x: 0.05, y: 0.18), line("12,5 g", x: 0.6, y: 0.185)], [.fat: 12.5], nil, false, [], nil)),
    .init("sugars beat carbs and saturated fat beats fat",
          ([header("per 100 g")] + labelRow("Grassi", "10 g", 0.12) + labelRow("di cui acidi grassi saturi", "4 g", 0.18)
            + labelRow("Carboidrati", "50 g", 0.24) + labelRow("di cui zuccheri", "30 g", 0.30),
           [.fat: 10, .saturatedFat: 4, .carbs: 50, .sugars: 30], nil, false, [], nil)),
    .init("less-than bound and trace become zero",
          ([line("Grassi <0,5 g", x: 0.05, y: 0.18), line("di cui saturi", x: 0.05, y: 0.24), line("tracce", x: 0.6, y: 0.24),
            line("Sale trace", x: 0.05, y: 0.30)],
           [.fat: 0, .saturatedFat: 0, .salt: 0], nil, false, [], nil)),
]

@Test(arguments: columnRuleRows)
private func columnsPriorityAndNotations(_ row: ColumnRow) {
    let value = row.value
    let parsed = LabelParser.parse(value.lines)
    for (key, expected) in value.values {
        #expect(parsed.values[key] == expected, "\(key)")
    }
    if let basis = value.basis {
        #expect(parsed.basis == basis)
    }
    if value.noPerServing {
        #expect(parsed.perServing == nil)
    }
    for key in value.absentPerServing {
        #expect(parsed.perServing?[key] == nil)
    }
    if let grams = value.servingGrams {
        #expect(parsed.servingGrams == grams)
    }
}

@Test func italianTwoColumnTableParsesEveryField() {
    let lines = [header("per 100 g"), header("porzione (30 g)", x: 0.8)]
        + tableRow("Energia", 0.12, ("1550 kJ / 370 kcal", 0.55), ("465 kJ / 111 kcal", 0.78))
        + tableRow("Grassi", 0.18, ("12,5 g", 0.6), ("3,8 g", 0.8))
        + tableRow("di cui zuccheri", 0.24, ("20 g", 0.6))
        + tableRow("Carboidrati", 0.30, ("45 g", 0.6), ("13,5 g", 0.8))
        + tableRow("Proteine", 0.36, ("8 g", 0.6), ("2,4 g", 0.8))
    let parsed = LabelParser.parse(lines)
    #expect(parsed.servingGrams == 30)
    #expect(parsed.basis == .per100g)
    #expect(parsed.values[.kcal] == 370)
    #expect(parsed.values[.kj] == 1550)
    #expect(parsed.values[.fat] == 12.5)
    #expect(parsed.values[.sugars] == 20)
    #expect(parsed.values[.carbs] == 45)
    #expect(parsed.per100?.kcal == 370)
    #expect(parsed.perServing?.fat == 3.8)
    #expect(parsed.perServing?.kcal == 111)
    #expect(!parsed.missing.contains(.kcal))
    #expect(parsed.missing == [.saturatedFat, .fiber, .salt])
}

@Test func synonymsResolveToNutrients() {
    let inputs = [
        "di cui acidi grassi saturi", "Grassi", "of which saturates", "Carboidrati di cui zuccheri", "Carbohydrates",
        "Fibra alimentare", "Fibre alimentari", "Protéine", "Sale", "Valore energetico", "salsa di pomodoro",
    ]
    #expect(inputs.map { NutrientSynonyms.target(for: $0) } == [
        .nutrient(.saturatedFat), .nutrient(.fat), .nutrient(.saturatedFat), .nutrient(.sugars), .nutrient(.carbs),
        .nutrient(.fiber), .nutrient(.fiber), .nutrient(.protein), .nutrient(.salt), .energy, nil,
    ])
}

private typealias CompletenessRow = Row<(lines: [OCRLine], warning: Bool?, mustMiss: [NutrientKey], mustNotMiss: [NutrientKey], noPer100: Bool)>

private let completenessRows: [CompletenessRow] = [
    .init("missing fields are reported",
          (labelRow("Energia", "370 kcal", 0.12) + labelRow("Grassi", "12,5 g", 0.18), nil, [.carbs, .protein], [.kj], true)),
    .init("inconsistent label is flagged",
          (labelRow("Energia", "900 kcal", 0.12) + labelRow("Grassi", "10 g", 0.18) + labelRow("Carboidrati", "10 g", 0.24) + labelRow("Proteine", "5 g", 0.30),
           true, [], [], false)),
    .init("consistent label is not flagged",
          (labelRow("Energia", "370 kcal", 0.12) + labelRow("Grassi", "12,5 g", 0.18) + labelRow("Carboidrati", "45 g", 0.24)
            + labelRow("Proteine", "8 g", 0.30),
           false, [], [], false)),
    .init("empty input reports everything missing", ([], false, [.kcal, .fat, .carbs, .protein], [], true)),
]

@Test(arguments: completenessRows)
private func missingAndInconsistentFieldsAreReported(_ row: CompletenessRow) {
    let value = row.value
    let parsed = LabelParser.parse(value.lines)
    if let warning = value.warning {
        #expect(parsed.consistencyWarning == warning)
    }
    #expect(value.mustMiss.allSatisfy(parsed.missing.contains))
    #expect(value.mustNotMiss.allSatisfy { !parsed.missing.contains($0) })
    if value.noPer100 {
        #expect(parsed.per100 == nil)
    }
}
