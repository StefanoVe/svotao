import Foundation
import NutritionCore
@testable import Habits

struct HabitsTestClock {
    let calendar: Calendar
    let now: Date

    init(nowHour: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        self.calendar = calendar
        self.now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: nowHour))!
    }

    func at(daysAgo: Int, hour: Int, minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    func item(_ key: String, _ slot: MealSlot, daysAgo: Int, hour: Int, minute: Int = 0) -> LoggedItem {
        LoggedItem(key: key, mealSlot: slot, loggedAt: at(daysAgo: daysAgo, hour: hour, minute: minute))
    }
}
