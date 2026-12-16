import Foundation
import NutritionCore

/// A local meal reminder to schedule (FR-017).
public struct PlannedReminder: Sendable, Equatable {
    public var slot: MealSlot
    public var fireDate: Date
    /// `meal-<slot>-<yyyy-MM-dd>`, stable for the same slot and day.
    public var identifier: String

    public init(slot: MealSlot, fireDate: Date, identifier: String) {
        self.slot = slot
        self.fireDate = fireDate
        self.identifier = identifier
    }
}

public enum ReminderModel {
    public static let minimumDaysForUsualTime = 4
    public static let reminderDelayMinutes = 30

    /// Median minute-of-day of the first log per day in `slot`, over the window.
    /// `nil` when fewer than 4 distinct days have a log in that slot.
    public static func usualMinute(
        for slot: MealSlot, items: [LoggedItem], now: Date, calendar: Calendar, windowDays: Int = 28
    ) -> Int? {
        var firstLogByDay: [Date: Date] = [:]
        for item in items where item.mealSlot == slot && item.loggedAt <= now {
            guard HabitTime.dayDifference(from: item.loggedAt, to: now, calendar: calendar) < windowDays
            else { continue }
            let day = calendar.startOfDay(for: item.loggedAt)
            if let existing = firstLogByDay[day], existing <= item.loggedAt { continue }
            firstLogByDay[day] = item.loggedAt
        }
        guard firstLogByDay.count >= minimumDaysForUsualTime else { return nil }
        return HabitTime.median(firstLogByDay.values.map { HabitTime.minuteOfDay($0, calendar: calendar) })
    }

    /// Reminder time for a usual minute: 30 minutes later.
    public static func reminderMinute(usual: Int) -> Int {
        usual + reminderDelayMinutes
    }

    /// Reminders for the next `days` days (today included), at most one per slot per day.
    /// Skips today's slots already logged and times already in the past.
    public static func plan(
        days: Int = 7, from now: Date, usualMinutes: [MealSlot: Int],
        loggedSlotsToday: Set<MealSlot>, calendar: Calendar
    ) -> [PlannedReminder] {
        let today = calendar.startOfDay(for: now)
        var planned: [PlannedReminder] = []
        for offset in 0..<max(0, days) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            for slot in MealSlot.allCases {
                guard let usual = usualMinutes[slot] else { continue }
                if offset == 0 && loggedSlotsToday.contains(slot) { continue }
                guard
                    let fireDate = calendar.date(
                        byAdding: .minute, value: reminderMinute(usual: usual), to: day),
                    fireDate > now
                else { continue }
                planned.append(
                    PlannedReminder(
                        slot: slot, fireDate: fireDate,
                        identifier: identifier(slot: slot, day: day, calendar: calendar)))
            }
        }
        return planned.sorted { $0.fireDate < $1.fireDate }
    }

    static func identifier(slot: MealSlot, day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        func pad(_ value: Int?) -> String {
            let number = value ?? 0
            return number < 10 ? "0\(number)" : "\(number)"
        }
        return "meal-\(slot.rawValue)-\(parts.year ?? 0)-\(pad(parts.month))-\(pad(parts.day))"
    }
}
