import Foundation
import Testing
@testable import NutritionCore

let utc = gregorian("UTC", firstWeekday: 1)
let rome = gregorian("Europe/Rome", firstWeekday: 2)

func gregorian(_ zone: String, firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    calendar.firstWeekday = firstWeekday
    return calendar
}

func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, in calendar: Calendar = utc) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

func expectSame(_ a: Nutrients, _ b: Nutrients) {
    for key in NutrientKey.allCases {
        switch (a[key], b[key]) {
        case (nil, nil): break
        case let (x?, y?): #expect(abs(x - y) < 1e-9, "\(key): \(x) != \(y)")
        default: Issue.record("\(key): nil mismatch")
        }
    }
}
