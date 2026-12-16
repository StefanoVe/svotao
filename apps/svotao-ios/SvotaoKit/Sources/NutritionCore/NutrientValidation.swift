import Foundation

/// A hard validation error on a food's nutrition values (data-model.md `Food`, Validation).
public enum ValidationIssue: Sendable, Equatable {
    /// A value is below zero.
    case negativeValue(NutrientKey)
    /// A macro or salt value is above 100 per 100 g/ml (energy is exempt).
    case exceedsHundred(NutrientKey)
    /// `saturatedFat` is greater than `fat`.
    case saturatedFatExceedsFat
    /// `sugars` is greater than `carbs`.
    case sugarsExceedCarbs
}

/// Outcome of `NutrientValidation.validate`.
///
/// `errors` block saving. `consistencyWarning` does not: the food is saved with
/// `consistencyWarning = true` (data-model.md `Food`, FR-008).
public struct ValidationResult: Sendable, Equatable {
    public var errors: [ValidationIssue]
    public var consistencyWarning: Bool

    public init(errors: [ValidationIssue], consistencyWarning: Bool) {
        self.errors = errors
        self.consistencyWarning = consistencyWarning
    }

    /// `true` when there are no hard errors.
    public var isValid: Bool { errors.isEmpty }
}

/// Validation rules for `Nutrients` (data-model.md `Food`, Validation).
public enum NutrientValidation {
    /// Upper bound for a single macro, salt or fibre value per 100 g/ml.
    public static let maxPer100 = 100.0
    /// Maximum relative difference between stated kcal and the energy computed from macros.
    public static let consistencyTolerance = 0.15
    /// Below this absolute kcal, a food with kcal 0 is only flagged when the computed energy is larger.
    public static let zeroEnergyThreshold = 5.0

    /// Validates one food's nutrition values.
    ///
    /// The per-100 limit applies to both `per100g` and `per100ml` foods, so `basis` does not change
    /// the rules. It is accepted so that callers pass the full context of the food.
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

    /// `true` when the stated kcal does not match the energy computed from the macros
    /// (4·carbs + 4·protein + 9·fat + 2·fiber, fiber nil counts as 0), beyond 15%.
    /// When kcal is 0, the warning is raised only if the computed energy is above 5.
    static func isEnergyInconsistent(_ n: Nutrients) -> Bool {
        let computed = 4 * n.carbs + 4 * n.protein + 9 * n.fat + 2 * (n.fiber ?? 0)
        guard n.kcal != 0 else { return computed > zeroEnergyThreshold }
        return abs(n.kcal - computed) / n.kcal > consistencyTolerance
    }

    /// `true` when both kcal and kJ are present and they differ by more than 15%
    /// (kJ converted with ÷ 4.184). When kcal is 0, a mismatch is raised only if the kJ-derived
    /// kcal is above 5. If either value is missing, there is nothing to compare, so `false`.
    public static func energyMismatch(kcal: Double?, kj: Double?) -> Bool {
        guard let kcal, let kj else { return false }
        let fromKJ = Nutrients.kcal(fromKJ: kj)
        guard kcal != 0 else { return abs(fromKJ) > zeroEnergyThreshold }
        return abs(kcal - fromKJ) / abs(kcal) > consistencyTolerance
    }
}
