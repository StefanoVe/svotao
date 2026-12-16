import Foundation
import NutritionCore

/// Day type a habit is grouped by.
public enum WeekdayType: String, Codable, Sendable, CaseIterable {
    case weekday, weekend
}

/// One logged item as seen by the habit engine. The app maps its diary entries into this value.
public struct LoggedItem: Sendable, Equatable {
    /// Food or recipe id, or a hash of the meal group.
    public var key: String
    public var mealSlot: MealSlot
    public var loggedAt: Date

    public init(key: String, mealSlot: MealSlot, loggedAt: Date) {
        self.key = key
        self.mealSlot = mealSlot
        self.loggedAt = loggedAt
    }
}

/// A derived habit (data-model.md `HabitPattern`). Can be rebuilt at any time.
public struct HabitPattern: Sendable, Equatable {
    public var key: String
    public var mealSlot: MealSlot
    public var weekdayType: WeekdayType
    public var medianMinuteOfDay: Int
    public var score: Double
    public var lastSeen: Date

    public init(
        key: String, mealSlot: MealSlot, weekdayType: WeekdayType, medianMinuteOfDay: Int,
        score: Double, lastSeen: Date
    ) {
        self.key = key
        self.mealSlot = mealSlot
        self.weekdayType = weekdayType
        self.medianMinuteOfDay = medianMinuteOfDay
        self.score = score
        self.lastSeen = lastSeen
    }
}

public enum HabitEngine {
    private struct GroupID: Hashable {
        let key: String
        let slot: MealSlot
        let type: WeekdayType
    }

    private struct Group {
        var minutes: [Int] = []
        var score: Double = 0
        var lastSeen: Date = .distantPast
    }

    /// Scores every (key, meal slot, weekday type) group over the last `windowDays` days.
    /// Each occurrence adds `0.5^(ageDays / halfLifeDays)` to the score of its group.
    public static func patterns(
        from items: [LoggedItem], now: Date, calendar: Calendar,
        windowDays: Int = 28, halfLifeDays: Double = 7
    ) -> [HabitPattern] {
        var groups: [GroupID: Group] = [:]
        for item in items where item.loggedAt <= now {
            let age = HabitTime.dayDifference(from: item.loggedAt, to: now, calendar: calendar)
            guard age < windowDays else { continue }
            let id = GroupID(
                key: item.key, slot: item.mealSlot,
                type: HabitTime.weekdayType(of: item.loggedAt, calendar: calendar))
            var group = groups[id, default: Group()]
            group.minutes.append(HabitTime.minuteOfDay(item.loggedAt, calendar: calendar))
            group.score += pow(0.5, Double(age) / halfLifeDays)
            group.lastSeen = max(group.lastSeen, item.loggedAt)
            groups[id] = group
        }
        return groups.map { id, group in
            HabitPattern(
                key: id.key, mealSlot: id.slot, weekdayType: id.type,
                medianMinuteOfDay: HabitTime.median(group.minutes) ?? 0,
                score: group.score, lastSeen: group.lastSeen)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.key < rhs.key
        }
    }

    /// Top patterns for the meal slot and weekday type of `now`, by score; ties go to the
    /// pattern whose median time is closer to the current time.
    public static func suggestions(
        patterns: [HabitPattern], now: Date, calendar: Calendar, limit: Int = 5
    ) -> [HabitPattern] {
        let minute = HabitTime.minuteOfDay(now, calendar: calendar)
        let slot = MealSlot.defaultSlot(minuteOfDay: minute)
        let type = HabitTime.weekdayType(of: now, calendar: calendar)
        return patterns
            .filter { $0.mealSlot == slot && $0.weekdayType == type }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                let lhsDistance = abs(lhs.medianMinuteOfDay - minute)
                let rhsDistance = abs(rhs.medianMinuteOfDay - minute)
                if lhsDistance != rhsDistance { return lhsDistance < rhsDistance }
                return lhs.key < rhs.key
            }
            .prefix(max(0, limit))
            .map { $0 }
    }
}

/// Calendar helpers shared by the habit types. All of them take the calendar explicitly.
enum HabitTime {
    /// Whole calendar days from the day of `start` to the day of `end`.
    static func dayDifference(from start: Date, to end: Date, calendar: Calendar) -> Int {
        calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)
        ).day ?? 0
    }

    static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static func weekdayType(of date: Date, calendar: Calendar) -> WeekdayType {
        // Gregorian numbering: 1 = Sunday, 7 = Saturday.
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7 ? .weekend : .weekday
    }

    /// Median of integers; for an even count, the lower-middle average rounded down.
    static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
