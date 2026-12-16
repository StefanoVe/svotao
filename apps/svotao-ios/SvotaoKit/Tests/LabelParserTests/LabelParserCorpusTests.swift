import Foundation
import NutritionCore
import Testing
import LabelParser

private struct ExpectedLabel: Decodable {
    let basis: Basis
    let per100: [String: Double]?
    let perServing: [String: Double]?
    let servingGrams: Double?
}

/// Runs the parser over every `<id>.ocr.json` / `<id>.expected.json` pair in the bundled corpus.
struct LabelParserCorpusTests {
    @Test func corpusMeetsAccuracyTarget() throws {
        let root = try #require(Bundle.module.url(forResource: "labels", withExtension: nil))
        let ocrFiles = try FileManager.default
            .contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".ocr.json") }
            .sorted { $0.path < $1.path }
        #expect(!ocrFiles.isEmpty)

        var total = 0
        var correct = 0
        var misses: [String] = []

        for ocrURL in ocrFiles {
            let id = String(ocrURL.lastPathComponent.dropLast(".ocr.json".count))
            let expectedURL = root.appendingPathComponent("\(id).expected.json")
            let lines = try JSONDecoder().decode([OCRLine].self, from: Data(contentsOf: ocrURL))
            let expected = try JSONDecoder().decode(ExpectedLabel.self, from: Data(contentsOf: expectedURL))
            let parsed = LabelParser.parse(lines)

            func check(_ column: String, _ values: [String: Double]?, _ actual: (NutrientKey) -> Double?) {
                for (name, want) in (values ?? [:]).sorted(by: { $0.key < $1.key }) {
                    total += 1
                    let got = NutrientKey(rawValue: name).flatMap(actual)
                    let tolerance = max(0.05, abs(want) * 0.01)
                    if let got, abs(got - want) <= tolerance {
                        correct += 1
                    } else {
                        let gotText = got.map { String($0) } ?? "nil"
                        misses.append("\(id) \(column).\(name): expected \(want), got \(gotText)")
                    }
                }
            }

            check("per100", expected.per100) { parsed.values[$0] }
            check("perServing", expected.perServing) { parsed.perServing?[$0] }

            if let grams = expected.servingGrams {
                total += 1
                if let got = parsed.servingGrams, abs(got - grams) <= 0.05 {
                    correct += 1
                } else {
                    misses.append("\(id) servingGrams: expected \(grams), got \(parsed.servingGrams.map { String($0) } ?? "nil")")
                }
            }

            total += 1
            if parsed.basis == expected.basis {
                correct += 1
            } else {
                misses.append("\(id) basis: expected \(expected.basis.rawValue), got \(parsed.basis.rawValue)")
            }
        }

        let percent = total == 0 ? 0 : Double(correct) * 100 / Double(total)
        print("Label corpus: \(ocrFiles.count) labels, \(correct)/\(total) values correct (\(String(format: "%.1f", percent))%)")
        for miss in misses {
            print("  miss: \(miss)")
        }
        #expect(percent >= 90)
    }
}
