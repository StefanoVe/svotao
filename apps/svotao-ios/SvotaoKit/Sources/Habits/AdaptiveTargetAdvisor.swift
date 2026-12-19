import Foundation

public struct WeightPoint: Sendable, Equatable {
    public var date: Date
    public var kg: Double

    public init(date: Date, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

public struct TargetProposal: Sendable, Equatable {
    public var currentKcal: Int
    public var proposedKcal: Int
    public var observedRateKgPerWeek: Double
    public var goalRateKgPerWeek: Double

    public init(
        currentKcal: Int, proposedKcal: Int, observedRateKgPerWeek: Double,
        goalRateKgPerWeek: Double
    ) {
        self.currentKcal = currentKcal
        self.proposedKcal = proposedKcal
        self.observedRateKgPerWeek = observedRateKgPerWeek
        self.goalRateKgPerWeek = goalRateKgPerWeek
    }
}

public enum AdaptiveTargetAdvisor {
    public static let windowDays = 21
    public static let minimumPoints = 4
    public static let minimumSpanDays = 14
    public static let toleranceKgPerWeek = 0.15
    public static let kcalPerKg = 7700.0
    public static let maxAdjustmentKcal = 300.0
    public static let kcalFloor = 1200

    public static func proposal(
        points: [WeightPoint], currentKcal: Int, goalRateKgPerWeek: Double,
        now: Date, calendar: Calendar
    ) -> TargetProposal? {
        let recent = points
            .filter {
                $0.date <= now
                    && HabitTime.dayDifference(from: $0.date, to: now, calendar: calendar) < windowDays
            }
            .sorted { $0.date < $1.date }
        guard recent.count >= minimumPoints, let first = recent.first, let last = recent.last else {
            return nil
        }
        guard HabitTime.dayDifference(from: first.date, to: last.date, calendar: calendar) >= minimumSpanDays
        else { return nil }

        guard let slopePerDay = leastSquaresSlope(
            xs: recent.map { Double(HabitTime.dayDifference(from: first.date, to: $0.date, calendar: calendar)) },
            ys: recent.map(\.kg))
        else { return nil }
        let observedRate = slopePerDay * 7

        guard abs(observedRate - goalRateKgPerWeek) > toleranceKgPerWeek else { return nil }

        let kcalPerDay = (goalRateKgPerWeek - observedRate) * kcalPerKg / 7
        let clamped = min(max(kcalPerDay, -maxAdjustmentKcal), maxAdjustmentKcal)
        let rounded = Int(((Double(currentKcal) + clamped) / 10).rounded()) * 10
        let proposed = max(kcalFloor, rounded)
        guard proposed != currentKcal else { return nil }

        return TargetProposal(
            currentKcal: currentKcal, proposedKcal: proposed,
            observedRateKgPerWeek: observedRate, goalRateKgPerWeek: goalRateKgPerWeek)
    }

    static func leastSquaresSlope(xs: [Double], ys: [Double]) -> Double? {
        let count = Double(xs.count)
        guard count > 0 else { return nil }
        let meanX = xs.reduce(0, +) / count
        let meanY = ys.reduce(0, +) / count
        var covariance = 0.0
        var variance = 0.0
        for (x, y) in zip(xs, ys) {
            covariance += (x - meanX) * (y - meanY)
            variance += (x - meanX) * (x - meanX)
        }
        guard variance > 0 else { return nil }
        return covariance / variance
    }
}
