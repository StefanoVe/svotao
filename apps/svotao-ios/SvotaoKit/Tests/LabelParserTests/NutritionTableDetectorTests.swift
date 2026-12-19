import Foundation
import NutritionCore
import Testing
@testable import LabelParser

private func line(_ text: String, row: Int = 0) -> OCRLine {
    OCRLine(
        text: text, box: BoundingBox(x: 0.1, y: 0.05 + Double(row) * 0.08, width: 0.8, height: 0.04),
        confidence: 0.9)
}

private func classify(_ lines: [OCRLine]) -> Bool {
    NutritionTableDetector.evaluate(lines: lines, parsed: LabelParser.parse(lines))
}

private func parsedLabel(_ values: [NutrientKey: Double]) -> ParsedLabel {
    ParsedLabel(
        per100: nil, perServing: nil, servingGrams: nil, basis: .per100g,
        values: values, missing: [], confidence: [:], consistencyWarning: false)
}

private func loadLines(_ name: String) throws -> [OCRLine] {
    let root = try #require(Bundle.module.url(forResource: "labels", withExtension: nil))
    let url = root.appendingPathComponent("\(name).ocr.json")
    return try JSONDecoder().decode([OCRLine].self, from: Data(contentsOf: url))
}

private let keywordLines = [
    line("Energia 370 kcal"),
    line("Grassi 12 g"),
    line("Carboidrati 40 g"),
    line("Proteine 5 g"),
]

private let extraNumberLines = [
    line("Porzione 30 g"),
    line("Dosi 1 g"),
    line("Lotto 2 mg"),
    line("Umidità 4 %"),
    line("Peso 500 g"),
]

private let fullParsed = parsedLabel([.kcal: 370, .fat: 12, .carbs: 40, .protein: 5])

struct NutritionTableDetectorTests {
    @Test func everyExistingLabelFixtureIsTable() throws {
        let root = try #require(Bundle.module.url(forResource: "labels", withExtension: nil))
        let ocrFiles = try FileManager.default
            .contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".ocr.json") }
        #expect(!ocrFiles.isEmpty)

        for url in ocrFiles {
            let name = String(url.lastPathComponent.dropLast(".ocr.json".count))
            let lines = try JSONDecoder().decode([OCRLine].self, from: Data(contentsOf: url))
            let isNegative = name.hasSuffix("-negative")
            #expect(classify(lines) == !isNegative, "\(name)")
        }
    }

    @Test(arguments: ["front-of-pack-negative", "menu-negative", "plate-negative", "recipe-card-negative"])
    func negativeFixtureIsNotTable(name: String) throws {
        let lines = try loadLines(name)
        #expect(!classify(lines))
    }

    @Test func keywordConditionAtThresholdPasses() {
        #expect(!NutritionTableDetector.evaluate(
            lines: Array(keywordLines.prefix(2)) + extraNumberLines,
            parsed: fullParsed))
        #expect(NutritionTableDetector.evaluate(
            lines: Array(keywordLines.prefix(3)) + extraNumberLines,
            parsed: fullParsed))
        #expect(NutritionTableDetector.evaluate(
            lines: keywordLines + extraNumberLines,
            parsed: fullParsed))
    }

    @Test func numberWithUnitConditionAtThresholdPasses() {
        let keywordLabelsOnly = [line("Energia"), line("Grassi"), line("Carboidrati")]
        #expect(!NutritionTableDetector.evaluate(
            lines: keywordLabelsOnly + Array(extraNumberLines.prefix(3)),
            parsed: fullParsed))
        #expect(NutritionTableDetector.evaluate(
            lines: keywordLabelsOnly + Array(extraNumberLines.prefix(4)),
            parsed: fullParsed))
        #expect(NutritionTableDetector.evaluate(
            lines: keywordLabelsOnly + extraNumberLines,
            parsed: fullParsed))
    }

    @Test func parsedConditionAtThresholdPasses() {
        let lines = keywordLines + extraNumberLines
        let twoMacros = parsedLabel([.kcal: 370, .fat: 12, .carbs: 40])
        let threeMacros = parsedLabel([.kcal: 370, .fat: 12, .carbs: 40, .protein: 5])
        let kjOnly = parsedLabel([.kj: 1550, .fat: 12, .carbs: 40, .protein: 5])
        let noEnergy = parsedLabel([.fat: 12, .carbs: 40, .protein: 5, .sugars: 2])

        #expect(!NutritionTableDetector.evaluate(lines: lines, parsed: twoMacros))
        #expect(NutritionTableDetector.evaluate(lines: lines, parsed: threeMacros))
        #expect(NutritionTableDetector.evaluate(lines: lines, parsed: kjOnly))
        #expect(!NutritionTableDetector.evaluate(lines: lines, parsed: noEnergy))
    }

    @Test func fullTableWithAllConditionsIsTable() {
        let lines = [
            line("Valori nutrizionali", row: 0),
            line("per 100 g", row: 1),
            line("Energia 1550 kJ / 370 kcal", row: 2),
            line("Grassi 12,5 g", row: 3),
            line("di cui saturi 4,1 g", row: 4),
            line("Carboidrati 45 g", row: 5),
            line("di cui zuccheri 20 g", row: 6),
            line("Proteine 8 g", row: 7),
            line("Sale 0,9 g", row: 8),
        ]
        #expect(classify(lines))
    }
}
