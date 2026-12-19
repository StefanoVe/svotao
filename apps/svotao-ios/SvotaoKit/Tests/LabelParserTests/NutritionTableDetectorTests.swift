import Foundation
import NutritionCore
import Testing
@testable import LabelParser

private func line(_ text: String, row: Int = 0) -> OCRLine {
    OCRLine(text: text, box: BoundingBox(x: 0.1, y: 0.05 + Double(row) * 0.08, width: 0.8, height: 0.04), confidence: 0.9)
}

private func classify(_ lines: [OCRLine]) -> Bool {
    NutritionTableDetector.evaluate(lines: lines, parsed: LabelParser.parse(lines))
}

private func parsedLabel(_ values: [NutrientKey: Double]) -> ParsedLabel {
    ParsedLabel(per100: nil, perServing: nil, servingGrams: nil, basis: .per100g, values: values, missing: [],
                confidence: [:], consistencyWarning: false)
}

private let keywordLines = [line("Energia 370 kcal"), line("Grassi 12 g"), line("Carboidrati 40 g"), line("Proteine 5 g")]
private let keywordLabelsOnly = [line("Energia"), line("Grassi"), line("Carboidrati")]
private let extraNumberLines = [
    line("Porzione 30 g"), line("Dosi 1 g"), line("Lotto 2 mg"), line("Umidità 4 %"), line("Peso 500 g"),
]
private let keywordAndExtra = keywordLines + extraNumberLines
private let twoKeywordAndExtra = Array(keywordLines.prefix(2)) + extraNumberLines
private let threeKeywordAndExtra = Array(keywordLines.prefix(3)) + extraNumberLines
private let labelsWithThreeNumbers = keywordLabelsOnly + Array(extraNumberLines.prefix(3))
private let labelsWithFourNumbers = keywordLabelsOnly + Array(extraNumberLines.prefix(4))

private let fullTableLines = [
    line("Valori nutrizionali", row: 0), line("per 100 g", row: 1), line("Energia 1550 kJ / 370 kcal", row: 2),
    line("Grassi 12,5 g", row: 3), line("di cui saturi 4,1 g", row: 4), line("Carboidrati 45 g", row: 5),
    line("di cui zuccheri 20 g", row: 6), line("Proteine 8 g", row: 7), line("Sale 0,9 g", row: 8),
]

private let fourMacros: [NutrientKey: Double] = [.kcal: 370, .fat: 12, .carbs: 40, .protein: 5]

private typealias ThresholdRow = Row<(lines: [OCRLine], values: [NutrientKey: Double]?, isTable: Bool)>

private let detectorThresholdRows: [ThresholdRow] = [
    .init("two keyword lines fail", (twoKeywordAndExtra, fourMacros, false)),
    .init("three keyword lines pass", (threeKeywordAndExtra, fourMacros, true)),
    .init("all keyword lines pass", (keywordAndExtra, fourMacros, true)),
    .init("three number-with-unit lines fail", (labelsWithThreeNumbers, fourMacros, false)),
    .init("four number-with-unit lines pass", (labelsWithFourNumbers, fourMacros, true)),
    .init("two parsed macros fail", (keywordAndExtra, [.kcal: 370, .fat: 12, .carbs: 40], false)),
    .init("three parsed macros pass", (keywordAndExtra, fourMacros, true)),
    .init("kJ only energy passes", (keywordAndExtra, [.kj: 1550, .fat: 12, .carbs: 40, .protein: 5], true)),
    .init("no energy fails", (keywordAndExtra, [.fat: 12, .carbs: 40, .protein: 5, .sugars: 2], false)),
    .init("full table with all conditions", (fullTableLines, nil, true)),
]

struct DetectorFixtureTests {
    @Test func everyLabelFixtureClassifiesAsItsName() throws {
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
}

@Suite struct DetectorThresholdTests {
    @Test(arguments: detectorThresholdRows)
    private func thresholdsDecideTable(_ row: ThresholdRow) {
        let parsed = row.value.values.map(parsedLabel) ?? LabelParser.parse(row.value.lines)
        #expect(NutritionTableDetector.evaluate(lines: row.value.lines, parsed: parsed) == row.value.isTable)
    }
}
