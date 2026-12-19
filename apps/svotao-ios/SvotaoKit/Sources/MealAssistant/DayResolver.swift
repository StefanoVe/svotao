import Foundation

public enum DayKind: String, Codable, Sendable {
    case none
    case today
    case yesterday
    case dayBeforeYesterday
    case weekday
    case date
    case tomorrow
}

public struct DayToken: Codable, Equatable, Sendable {
    public var kind: DayKind
    public var weekday: Int?
    public var dayOfMonth: Int?
    public var month: Int?

    public init(kind: DayKind, weekday: Int? = nil, dayOfMonth: Int? = nil, month: Int? = nil) {
        self.kind = kind
        self.weekday = weekday
        self.dayOfMonth = dayOfMonth
        self.month = month
    }
}

public struct DayResolver: Sendable {
    public let calendar: Calendar
    public let now: Date

    public init(calendar: Calendar, now: Date) {
        self.calendar = calendar
        self.now = now
    }

    public func resolve(_ token: DayToken, diaryDay: Date) -> Date {
        let fallback = calendar.startOfDay(for: diaryDay)
        guard let resolved = candidateDay(for: token), resolved <= today else {
            return fallback
        }
        return resolved
    }

    private var today: Date {
        calendar.startOfDay(for: now)
    }

    private var todayComponents: DateComponents {
        calendar.dateComponents([.year, .month], from: today)
    }

    private func candidateDay(for token: DayToken) -> Date? {
        switch token.kind {
        case .none, .tomorrow:
            nil
        case .today:
            today
        case .yesterday:
            dayOffset(-1)
        case .dayBeforeYesterday:
            dayOffset(-2)
        case .weekday:
            token.weekday.flatMap(mostRecentWeekday)
        case .date:
            dateCandidate(token)
        }
    }

    private func dayOffset(_ days: Int) -> Date? {
        calendar.date(byAdding: .day, value: days, to: today).map(calendar.startOfDay(for:))
    }

    private func mostRecentWeekday(_ weekday: Int) -> Date? {
        guard (1...7).contains(weekday) else { return nil }
        let calendarWeekday = weekday % 7 + 1
        return (0..<7)
            .compactMap { dayOffset(-$0) }
            .first { calendar.component(.weekday, from: $0) == calendarWeekday }
    }

    private func dateCandidate(_ token: DayToken) -> Date? {
        guard let dayOfMonth = token.dayOfMonth else { return nil }
        if let month = token.month {
            return monthDayInCurrentOrPreviousYear(month: month, dayOfMonth: dayOfMonth)
        }
        return monthDayInCurrentOrPreviousMonth(dayOfMonth: dayOfMonth)
    }

    private func monthDayInCurrentOrPreviousYear(month: Int, dayOfMonth: Int) -> Date? {
        guard let year = todayComponents.year else { return nil }
        if let thisYear = existingDay(year: year, month: month, dayOfMonth: dayOfMonth), thisYear <= today {
            return thisYear
        }
        return existingDay(year: year - 1, month: month, dayOfMonth: dayOfMonth)
    }

    private func monthDayInCurrentOrPreviousMonth(dayOfMonth: Int) -> Date? {
        guard let year = todayComponents.year, let month = todayComponents.month else { return nil }
        if let thisMonth = existingDay(year: year, month: month, dayOfMonth: dayOfMonth), thisMonth <= today {
            return thisMonth
        }
        guard let previous = previousMonth(year: year, month: month) else { return nil }
        return existingDay(year: previous.year, month: previous.month, dayOfMonth: dayOfMonth)
    }

    private func previousMonth(year: Int, month: Int) -> (year: Int, month: Int)? {
        guard
            let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
            let previous = calendar.date(byAdding: .month, value: -1, to: firstOfMonth)
        else { return nil }
        let parts = calendar.dateComponents([.year, .month], from: previous)
        guard let previousYear = parts.year, let previousMonth = parts.month else { return nil }
        return (previousYear, previousMonth)
    }

    private func existingDay(year: Int, month: Int, dayOfMonth: Int) -> Date? {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth)) else {
            return nil
        }
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard parts.month == month, parts.day == dayOfMonth else { return nil }
        return calendar.startOfDay(for: date)
    }
}
