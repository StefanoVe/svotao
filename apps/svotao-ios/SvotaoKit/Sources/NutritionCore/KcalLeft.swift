import Foundation

public struct KcalEntry: Sendable, Equatable {
    public let day: Date
    public let kcal: Double

    public init(day: Date, kcal: Double) {
        self.day = day
        self.kcal = kcal
    }
}

public struct KcalLeftDay: Sendable, Equatable {
    public let day: Date
    public let progress: MacroProgress
}

public enum KcalLeft {
    public static func perDay(_ entries: [KcalEntry], target: Double?, calendar: Calendar) -> [KcalLeftDay] {
        let eatenByDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.day) }
            .mapValues { $0.reduce(0) { $0 + $1.kcal } }

        return eatenByDay
            .sorted { $0.key < $1.key }
            .map { day, eaten in
                KcalLeftDay(
                    day: day,
                    progress: MacroProgress.make(goal: .kcal, eaten: eaten, target: target))
            }
    }
}
