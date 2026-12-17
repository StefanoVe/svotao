import Foundation

/// Which title the diary header shows for a selected day (data-model.md `WeekStrip.titleKind`).
public enum DayTitleKind: Sendable, Equatable {
    case today, yesterday, other
}

/// Pure date math for the week strip. Every function takes the calendar, so first weekday,
/// time zone and DST are the caller's choice (research R3).
public enum WeekStrip {
    /// Start of the week containing `date`, honouring `calendar.firstWeekday`.
    public static func weekStart(containing date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Seven start-of-day dates from `weekStart`, built with calendar day arithmetic (DST-safe).
    public static func days(weekStart: Date, calendar: Calendar) -> [Date] {
        let start = calendar.startOfDay(for: weekStart)
        return (0..<7).map { index in
            calendar.date(byAdding: .day, value: index, to: start) ?? start
        }
    }

    /// The week start `offset` weeks away from the week that contains `anchor`. Any offset is valid.
    public static func weekStart(offset: Int, from anchor: Date, calendar: Calendar) -> Date {
        let base = weekStart(containing: anchor, calendar: calendar)
        return calendar.date(byAdding: .weekOfYear, value: offset, to: base) ?? base
    }

    /// Whole weeks from the week containing `anchor` to the week containing `week`.
    public static func offset(of week: Date, from anchor: Date, calendar: Calendar) -> Int {
        let from = weekStart(containing: anchor, calendar: calendar)
        let to = weekStart(containing: week, calendar: calendar)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        return Int((Double(days) / 7).rounded())
    }

    /// `.today`, `.yesterday` or `.other`, comparing calendar days.
    public static func titleKind(for day: Date, today: Date, calendar: Calendar) -> DayTitleKind {
        let target = calendar.startOfDay(for: day)
        let now = calendar.startOfDay(for: today)
        if target == now { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), target == yesterday {
            return .yesterday
        }
        return .other
    }

    /// Start of day of every input entry day; duplicates collapse.
    public static func markedDays(entryDays: [Date], calendar: Calendar) -> Set<Date> {
        Set(entryDays.map { calendar.startOfDay(for: $0) })
    }
}

/// The values one chip of the week strip renders (data-model.md `DayChip`).
public struct DayChip: Sendable, Equatable {
    /// Start of day.
    public let date: Date
    public let isSelected: Bool
    public let isToday: Bool
    /// `true` iff `date` is in `markedDays`. The caller passes start-of-day values, as `WeekStrip.markedDays` does.
    public let hasEntries: Bool
    /// Informational only: future days stay selectable and editable.
    public let isFuture: Bool

    private init(date: Date, isSelected: Bool, isToday: Bool, hasEntries: Bool, isFuture: Bool) {
        self.date = date
        self.isSelected = isSelected
        self.isToday = isToday
        self.hasEntries = hasEntries
        self.isFuture = isFuture
    }

    public static func make(
        date: Date, selectedDay: Date, today: Date, markedDays: Set<Date>, calendar: Calendar
    ) -> DayChip {
        let day = calendar.startOfDay(for: date)
        let now = calendar.startOfDay(for: today)
        return DayChip(
            date: day,
            isSelected: day == calendar.startOfDay(for: selectedDay),
            isToday: day == now,
            hasEntries: markedDays.contains(day),
            isFuture: day > now)
    }
}
