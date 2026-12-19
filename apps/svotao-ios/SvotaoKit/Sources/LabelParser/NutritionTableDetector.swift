import Foundation
import NutritionCore

public enum NutritionTableDetector {
    private static let minimumNutrientKeywords = 3
    private static let minimumNumberUnitTokens = 4
    private static let minimumMacroValues = 3
    private static let macroKeys: [NutrientKey] = [
        .fat, .saturatedFat, .carbs, .sugars, .fiber, .protein, .salt,
    ]

    public static func evaluate(lines: [OCRLine], parsed: ParsedLabel) -> Bool {
        distinctNutrientKeywords(in: lines) >= minimumNutrientKeywords
            && numberWithUnitCount(in: lines) >= minimumNumberUnitTokens
            && hasEnergyAndMacros(parsed)
    }

    private static func distinctNutrientKeywords(in lines: [OCRLine]) -> Int {
        var targets: [RowTarget] = []
        for line in lines {
            guard let target = NutrientSynonyms.target(for: line.text), !targets.contains(target) else {
                continue
            }
            targets.append(target)
        }
        return targets.count
    }

    private static func numberWithUnitCount(in lines: [OCRLine]) -> Int {
        lines.reduce(0) { count, line in
            count + foldText(line.text).matches(of: /\d+(?:[.,]\d+)?\s*(?:kcal|kj|mg|g|%)(?!\p{L})/).count
        }
    }

    private static func hasEnergyAndMacros(_ parsed: ParsedLabel) -> Bool {
        let hasEnergy = parsed.values[.kcal] != nil || parsed.values[.kj] != nil
        let macroCount = macroKeys.filter { parsed.values[$0] != nil }.count
        return hasEnergy && macroCount >= minimumMacroValues
    }
}
