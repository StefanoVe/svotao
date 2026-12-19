import Foundation

public enum Sex: String, Codable, Sendable, CaseIterable {
    case female, male
}

public enum ActivityLevel: String, Codable, Sendable, CaseIterable {
    case sedentary, light, moderate, active, veryActive

    public var factor: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .veryActive: 1.9
        }
    }
}

public enum Goal: String, Codable, Sendable, CaseIterable {
    case lose, maintain, gain
}

public struct TargetInput: Sendable, Equatable {
    public var sex: Sex
    public var birthDate: Date
    public var heightCm: Double
    public var weightKg: Double
    public var activityLevel: ActivityLevel
    public var goal: Goal
    public var weeklyRateKg: Double

    public init(
        sex: Sex, birthDate: Date, heightCm: Double, weightKg: Double,
        activityLevel: ActivityLevel, goal: Goal, weeklyRateKg: Double
    ) {
        self.sex = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.activityLevel = activityLevel
        self.goal = goal
        self.weeklyRateKg = weeklyRateKg
    }
}

public struct ComputedTargets: Sendable, Equatable {
    public var kcal: Int
    public var proteinG: Int
    public var carbsG: Int
    public var fatG: Int
    public var bmr: Double
    public var tdee: Double
    public var flooredAt1200: Bool

    public init(
        kcal: Int, proteinG: Int, carbsG: Int, fatG: Int, bmr: Double, tdee: Double,
        flooredAt1200: Bool
    ) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.bmr = bmr
        self.tdee = tdee
        self.flooredAt1200 = flooredAt1200
    }
}

public enum TargetCalculator {
    public static let minimumKcal = 1200
    public static let kcalPerKgFat = 7700.0
    public static let fatShare = 0.30

    public static func age(birthDate: Date, now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birthDate, to: now).year ?? 0
    }

    public static func bmr(
        sex: Sex, weightKg: Double, heightCm: Double, birthDate: Date, now: Date,
        calendar: Calendar = .current
    ) -> Double {
        let years = Double(age(birthDate: birthDate, now: now, calendar: calendar))
        let base = 10 * weightKg + 6.25 * heightCm - 5 * years
        switch sex {
        case .male: return base + 5
        case .female: return base - 161
        }
    }

    public static func compute(
        _ input: TargetInput, now: Date, calendar: Calendar = .current
    ) -> ComputedTargets {
        let bmr = bmr(
            sex: input.sex, weightKg: input.weightKg, heightCm: input.heightCm,
            birthDate: input.birthDate, now: now, calendar: calendar)
        let tdee = bmr * input.activityLevel.factor

        let dailyDelta = input.weeklyRateKg * kcalPerKgFat / 7
        let target: Double
        switch input.goal {
        case .lose: target = tdee - dailyDelta
        case .gain: target = tdee + dailyDelta
        case .maintain: target = tdee
        }

        let rounded = Int(target.rounded())
        let flooredAt1200 = rounded < minimumKcal
        let kcal = max(rounded, minimumKcal)

        let proteinPerKg = input.goal == .lose ? 1.6 : 1.2
        let proteinG = Int((proteinPerKg * input.weightKg).rounded())
        let fatG = Int((Double(kcal) * fatShare / 9).rounded())
        let remainingKcal = max(0, kcal - 4 * proteinG - 9 * fatG)
        let carbsG = Int((Double(remainingKcal) / 4).rounded())

        return ComputedTargets(
            kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG,
            bmr: bmr, tdee: tdee, flooredAt1200: flooredAt1200)
    }

    public static func macrosAreConsistent(kcal: Int, proteinG: Int, carbsG: Int, fatG: Int) -> Bool {
        let macroKcal = Double(4 * proteinG + 4 * carbsG + 9 * fatG)
        guard kcal > 0 else { return macroKcal == 0 }
        return abs(macroKcal - Double(kcal)) / Double(kcal) <= 0.05
    }
}
