import Foundation
import NutritionCore
import Testing
@testable import LabelParser

private func line(_ text: String, x: Double, y: Double, width: Double = 0.18, height: Double = 0.04) -> OCRLine {
    OCRLine(text: text, box: BoundingBox(x: x, y: y, width: width, height: height), confidence: 0.9)
}

struct LabelParserUnitTests {
    @Test func parsesItalianTwoColumnTable() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("porzione (30 g)", x: 0.8, y: 0.04),
            line("Energia", x: 0.05, y: 0.12),
            line("1550 kJ / 370 kcal", x: 0.55, y: 0.12),
            line("465 kJ / 111 kcal", x: 0.78, y: 0.12),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.18),
            line("3,8 g", x: 0.8, y: 0.18),
            line("di cui zuccheri", x: 0.05, y: 0.24),
            line("20 g", x: 0.6, y: 0.24),
            line("Carboidrati", x: 0.05, y: 0.30),
            line("45 g", x: 0.6, y: 0.30),
            line("13,5 g", x: 0.8, y: 0.30),
            line("Proteine", x: 0.05, y: 0.36),
            line("8 g", x: 0.6, y: 0.36),
            line("2,4 g", x: 0.8, y: 0.36),
        ]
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
        #expect(NutrientSynonyms.target(for: "di cui acidi grassi saturi") == .nutrient(.saturatedFat))
        #expect(NutrientSynonyms.target(for: "Grassi") == .nutrient(.fat))
        #expect(NutrientSynonyms.target(for: "of which saturates") == .nutrient(.saturatedFat))
        #expect(NutrientSynonyms.target(for: "Carboidrati di cui zuccheri") == .nutrient(.sugars))
        #expect(NutrientSynonyms.target(for: "Carbohydrates") == .nutrient(.carbs))
        #expect(NutrientSynonyms.target(for: "Fibra alimentare") == .nutrient(.fiber))
        #expect(NutrientSynonyms.target(for: "Fibre alimentari") == .nutrient(.fiber))
        #expect(NutrientSynonyms.target(for: "Protéine") == .nutrient(.protein))
        #expect(NutrientSynonyms.target(for: "Sale") == .nutrient(.salt))
        #expect(NutrientSynonyms.target(for: "Valore energetico") == .energy)
        #expect(NutrientSynonyms.target(for: "salsa di pomodoro") == nil)
    }

    @Test func kJOnlyDerivesKcalWithLowerConfidence() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("Energia", x: 0.05, y: 0.12),
            line("1550 kJ", x: 0.6, y: 0.12),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(abs((parsed.values[.kcal] ?? 0) - 1550 / 4.184) < 0.001)
        #expect(parsed.values[.kj] == 1550)
        #expect((parsed.confidence[.kcal] ?? 1) < (parsed.confidence[.kj] ?? 0))
    }

    @Test func energyPairOnOneLine() {
        let parsed = LabelParser.parse([line("Energia 1550 kJ / 370 kcal", x: 0.05, y: 0.12, width: 0.7)])
        #expect(parsed.values[.kcal] == 370)
        #expect(parsed.values[.kj] == 1550)
    }

    @Test func energyUnitsInNameApplyToUnitlessNumbers() {
        let lines = [
            line("Energia kJ/kcal", x: 0.05, y: 0.12),
            line("1550/370", x: 0.6, y: 0.12),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.kj] == 1550)
        #expect(parsed.values[.kcal] == 370)
    }

    @Test func energySplitOverTwoRows() {
        let lines = [
            line("Energia", x: 0.05, y: 0.12),
            line("1550 kJ", x: 0.6, y: 0.20),
            line("370 kcal", x: 0.6, y: 0.21),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.kcal] != nil)
    }

    @Test func commaDecimalsAndThousandsSeparator() {
        let lines = [
            line("Energia", x: 0.05, y: 0.12),
            line("1.550 kJ / 370 kcal", x: 0.6, y: 0.12),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.18),
            line("Proteine", x: 0.05, y: 0.24),
            line("8.0 g", x: 0.6, y: 0.24),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.kj] == 1550)
        #expect(parsed.values[.fat] == 12.5)
        #expect(parsed.values[.protein] == 8.0)
    }

    @Test func lessThanBoundAndTraceBecomeZero() {
        let lines = [
            line("Grassi <0,5 g", x: 0.05, y: 0.18),
            line("di cui saturi", x: 0.05, y: 0.24),
            line("tracce", x: 0.6, y: 0.24),
            line("Sale trace", x: 0.05, y: 0.30),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.fat] == 0)
        #expect(parsed.values[.saturatedFat] == 0)
        #expect(parsed.values[.salt] == 0)
    }

    @Test func valuesOnSeparateLinesOfTheSameRow() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.185),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.fat] == 12.5)
    }

    @Test func nameAndValuesOnOneLineUseOrderForColumns() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("per porzione (30 g)", x: 0.8, y: 0.04),
            line("Grassi 12,5 g 3,8 g", x: 0.05, y: 0.18, width: 0.9),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.fat] == 12.5)
        #expect(parsed.perServing?.fat == nil)
        #expect(parsed.servingGrams == 30)
    }

    @Test func mlHeaderSetsBasis() {
        let lines = [
            line("per 100 ml", x: 0.6, y: 0.04),
            line("Energia", x: 0.05, y: 0.12),
            line("43 kcal", x: 0.6, y: 0.12),
        ]
        #expect(LabelParser.parse(lines).basis == .per100ml)
    }

    @Test func percentColumnIsIgnored() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("% RI", x: 0.8, y: 0.04),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.18),
            line("18%", x: 0.8, y: 0.18),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.fat] == 12.5)
        #expect(parsed.perServing == nil)
    }

    @Test func sugarsBeatCarbsAndSaturatedBeatsFat() {
        let lines = [
            line("per 100 g", x: 0.6, y: 0.04),
            line("Grassi", x: 0.05, y: 0.12),
            line("10 g", x: 0.6, y: 0.12),
            line("di cui acidi grassi saturi", x: 0.05, y: 0.18),
            line("4 g", x: 0.6, y: 0.18),
            line("Carboidrati", x: 0.05, y: 0.24),
            line("50 g", x: 0.6, y: 0.24),
            line("di cui zuccheri", x: 0.05, y: 0.30),
            line("30 g", x: 0.6, y: 0.30),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.values[.fat] == 10)
        #expect(parsed.values[.saturatedFat] == 4)
        #expect(parsed.values[.carbs] == 50)
        #expect(parsed.values[.sugars] == 30)
    }

    @Test func missingFieldsAreReported() {
        let lines = [
            line("Energia", x: 0.05, y: 0.12),
            line("370 kcal", x: 0.6, y: 0.12),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.18),
        ]
        let parsed = LabelParser.parse(lines)
        #expect(parsed.missing.contains(.carbs))
        #expect(parsed.missing.contains(.protein))
        #expect(!parsed.missing.contains(.kj))
        #expect(parsed.per100 == nil)
    }

    @Test func inconsistentLabelIsFlagged() {
        let inconsistent = [
            line("Energia", x: 0.05, y: 0.12),
            line("900 kcal", x: 0.6, y: 0.12),
            line("Grassi", x: 0.05, y: 0.18),
            line("10 g", x: 0.6, y: 0.18),
            line("Carboidrati", x: 0.05, y: 0.24),
            line("10 g", x: 0.6, y: 0.24),
            line("Proteine", x: 0.05, y: 0.30),
            line("5 g", x: 0.6, y: 0.30),
        ]
        #expect(LabelParser.parse(inconsistent).consistencyWarning)

        let consistent = [
            line("Energia", x: 0.05, y: 0.12),
            line("370 kcal", x: 0.6, y: 0.12),
            line("Grassi", x: 0.05, y: 0.18),
            line("12,5 g", x: 0.6, y: 0.18),
            line("Carboidrati", x: 0.05, y: 0.24),
            line("45 g", x: 0.6, y: 0.24),
            line("Proteine", x: 0.05, y: 0.30),
            line("8 g", x: 0.6, y: 0.30),
        ]
        #expect(!LabelParser.parse(consistent).consistencyWarning)
    }

    @Test func emptyInputReportsEverythingMissing() {
        let parsed = LabelParser.parse([])
        #expect(parsed.per100 == nil)
        #expect(parsed.missing.isSuperset(of: [.kcal, .fat, .carbs, .protein]))
        #expect(!parsed.consistencyWarning)
    }
}
