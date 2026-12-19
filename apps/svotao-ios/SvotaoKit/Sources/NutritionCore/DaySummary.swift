import Foundation

public enum NutrientGoal: Sendable, Equatable, CaseIterable {
    case kcal, protein, carbs, fat
}

public enum ProgressState: Sendable, Equatable {
    case noTarget(eaten: Int)
    case left(Int)
    case over(Int)
}

public struct TargetValues: Sendable, Equatable {
    public var kcal: Int
    public var proteinG: Int
    public var carbsG: Int
    public var fatG: Int
    public var waterMl: Int

    public init(kcal: Int, proteinG: Int, carbsG: Int, fatG: Int, waterMl: Int) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.waterMl = waterMl
    }
}

public struct MacroProgress: Sendable, Equatable {
    public static let maxRingProgress = 2.0

    public let goal: NutrientGoal
    public let eaten: Double
    public let target: Double?
    public let state: ProgressState
    public let ringProgress: Double

    public static func make(goal: NutrientGoal, eaten: Double, target: Double?) -> MacroProgress {
        let eaten = max(eaten, 0)
        guard let target, target > 0 else {
            return MacroProgress(
                goal: goal, eaten: eaten, target: nil,
                state: .noTarget(eaten: wholeNumber(eaten.rounded())), ringProgress: 0)
        }

        let eatenRounded = eaten.rounded()
        let targetRounded = target.rounded()
        let state: ProgressState = eatenRounded > targetRounded
            ? .over(wholeNumber(eatenRounded - targetRounded))
            : .left(wholeNumber(targetRounded - eatenRounded))

        let ring = min(eaten / target, maxRingProgress)
        return MacroProgress(goal: goal, eaten: eaten, target: target, state: state, ringProgress: ring)
    }

    private static func wholeNumber(_ value: Double) -> Int {
        Int(min(max(value, 0), Double(Int.max / 2)))
    }
}

public enum DayStatus: Sendable, Equatable {
    case left(Int)
    case over(Int)
    case noTarget(eatenKcal: Int)
}

public struct DaySummary: Sendable, Equatable {
    public static let defaultWaterTargetMl = 2000

    public let day: Date
    public let totals: Nutrients
    public let stated: Set<NutrientKey>
    public let budgetKcal: Double?
    public let kcal: MacroProgress
    public let protein: MacroProgress
    public let carbs: MacroProgress
    public let fat: MacroProgress
    public let waterMl: Int
    public let waterTargetMl: Int
    public let waterFill: Double
    public let entryCount: Int
    public let hasEntries: Bool
    public let status: DayStatus

    public static func make(
        day: Date,
        snapshots: [Nutrients],
        target: TargetValues?,
        activeEnergyKcal: Double,
        waterMl: Int,
        calendar: Calendar
    ) -> DaySummary {
        let totals = Nutrients.total(snapshots)

        var stated: Set<NutrientKey> = [.kcal, .fat, .carbs, .protein]
        for key in [NutrientKey.saturatedFat, .sugars, .fiber, .salt]
        where snapshots.contains(where: { $0[key] != nil }) {
            stated.insert(key)
        }

        let budget: Double? = target.flatMap { target in
            target.kcal > 0 ? Double(target.kcal) + max(activeEnergyKcal, 0) : nil
        }
        let kcal = MacroProgress.make(goal: .kcal, eaten: totals.kcal, target: budget)

        let water = max(waterMl, 0)
        let waterTarget = target?.waterMl ?? defaultWaterTargetMl
        let fill = min(Double(water) / Double(max(waterTarget, 1)), 1)

        let status: DayStatus
        switch kcal.state {
        case .left(let value): status = .left(value)
        case .over(let value): status = .over(value)
        case .noTarget(let eaten): status = .noTarget(eatenKcal: eaten)
        }

        return DaySummary(
            day: calendar.startOfDay(for: day),
            totals: totals,
            stated: stated,
            budgetKcal: budget,
            kcal: kcal,
            protein: MacroProgress.make(goal: .protein, eaten: totals.protein, target: target.map { Double($0.proteinG) }),
            carbs: MacroProgress.make(goal: .carbs, eaten: totals.carbs, target: target.map { Double($0.carbsG) }),
            fat: MacroProgress.make(goal: .fat, eaten: totals.fat, target: target.map { Double($0.fatG) }),
            waterMl: water,
            waterTargetMl: waterTarget,
            waterFill: fill,
            entryCount: snapshots.count,
            hasEntries: !snapshots.isEmpty,
            status: status)
    }
}
