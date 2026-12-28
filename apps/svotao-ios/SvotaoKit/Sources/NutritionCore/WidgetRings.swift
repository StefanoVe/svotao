import Foundation

public enum RingFill: Sendable, Equatable {
    case empty
    case partial(Double)
    case full
    case lapped(excess: Double)
}

public struct RingSlot: Sendable, Equatable {
    public let goal: NutrientGoal
    public let centreRadius: Double
    public let width: Double
    public let grooveWidth: Double

    public var arcLength: Double { WidgetRings.sweep * 2 * .pi * centreRadius }

    public func fill(for progress: MacroProgress) -> RingFill {
        switch progress.state {
        case .noTarget:
            return .empty
        case .over:
            return .lapped(excess: clamp(progress.ringProgress - 1, lower: 5 / arcLength, upper: 1))
        case .left(0):
            return progress.eaten > 0 ? .full : .empty
        case .left:
            guard progress.eaten > 0 else { return .empty }
            return .partial(clamp(progress.ringProgress, lower: 2.5 / arcLength, upper: 1 - 2 / arcLength))
        }
    }

    private func clamp(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}

public enum WidgetRings {
    public static let side = 58.0
    public static let sweep = 0.75

    public static let slots: [RingSlot] = [
        RingSlot(goal: .kcal, centreRadius: 25.75, width: 5.5, grooveWidth: 1.5),
        RingSlot(goal: .protein, centreRadius: 19.625, width: 3.25, grooveWidth: 1.25),
        RingSlot(goal: .carbs, centreRadius: 14.625, width: 3.25, grooveWidth: 1.25),
        RingSlot(goal: .fat, centreRadius: 9.625, width: 3.25, grooveWidth: 1.25),
    ]

    public static func calorieCaption(for progress: MacroProgress) -> String {
        switch progress.state {
        case .left(let amount): "\(amount)"
        case .over(let amount): "+\(amount)"
        case .noTarget: "\(Int(progress.eaten.rounded()))"
        }
    }
}

extension DaySummary {
    public func progress(for goal: NutrientGoal) -> MacroProgress {
        switch goal {
        case .kcal: kcal
        case .protein: protein
        case .carbs: carbs
        case .fat: fat
        }
    }
}
