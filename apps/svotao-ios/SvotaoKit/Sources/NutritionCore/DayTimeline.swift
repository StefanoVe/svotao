import Foundation

public enum DayTimeline {
    public static func nextMidnight(after now: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86_400)
    }

    public static func reloadDate(after now: Date, calendar: Calendar) -> Date {
        min(now.addingTimeInterval(3_600), nextMidnight(after: now, calendar: calendar).addingTimeInterval(60))
    }
}

public struct ActiveEnergyReading: Codable, Sendable, Equatable {
    public let dayKey: String
    public let kcal: Double

    public init(kcal: Double, on day: Date, calendar: Calendar) {
        self.kcal = kcal.isFinite ? max(kcal, 0) : 0
        dayKey = Self.dayKey(for: day, calendar: calendar)
    }

    public func kcal(on day: Date, calendar: Calendar) -> Double {
        dayKey == Self.dayKey(for: day, calendar: calendar) ? kcal : 0
    }

    private static func dayKey(for day: Date, calendar: Calendar) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
