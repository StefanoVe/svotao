import Foundation

public enum ValidationIssue: Sendable, Equatable {
    case negativeValue(NutrientKey)
    case exceedsHundred(NutrientKey)
    case saturatedFatExceedsFat
    case sugarsExceedCarbs
}

public struct ValidationResult: Sendable, Equatable {
    public var errors: [ValidationIssue]
    public var consistencyWarning: Bool

    public init(errors: [ValidationIssue], consistencyWarning: Bool) {
        self.errors = errors
        self.consistencyWarning = consistencyWarning
    }

    public var isValid: Bool { errors.isEmpty }
}

public enum NutrientValidation {
    public static let maxPer100 = 100.0
    public static let consistencyTolerance = 0.15
    public static let zeroEnergyThreshold = 5.0

    public static func validate(_ n: Nutrients, basis: Basis) -> ValidationResult {
        var errors: [ValidationIssue] = []

        for key in NutrientKey.allCases {
            if let value = n[key], value < 0 {
                errors.append(.negativeValue(key))
            }
        }

        let limited: [NutrientKey] = [.fat, .saturatedFat, .carbs, .sugars, .fiber, .protein, .salt]
        for key in limited {
            if let value = n[key], value > maxPer100 {
                errors.append(.exceedsHundred(key))
            }
        }

        if let saturatedFat = n.saturatedFat, saturatedFat > n.fat {
            errors.append(.saturatedFatExceedsFat)
        }
        if let sugars = n.sugars, sugars > n.carbs {
            errors.append(.sugarsExceedCarbs)
        }

        return ValidationResult(
            errors: errors,
            consistencyWarning: isEnergyInconsistent(n))
    }

    static func isEnergyInconsistent(_ n: Nutrients) -> Bool {
        let computed = 4 * n.carbs + 4 * n.protein + 9 * n.fat + 2 * (n.fiber ?? 0)
        guard n.kcal != 0 else { return computed > zeroEnergyThreshold }
        return abs(n.kcal - computed) / n.kcal > consistencyTolerance
    }

    public static func energyMismatch(kcal: Double?, kj: Double?) -> Bool {
        guard let kcal, let kj else { return false }
        let fromKJ = Nutrients.kcal(fromKJ: kj)
        guard kcal != 0 else { return abs(fromKJ) > zeroEnergyThreshold }
        return abs(kcal - fromKJ) / abs(kcal) > consistencyTolerance
    }
}
