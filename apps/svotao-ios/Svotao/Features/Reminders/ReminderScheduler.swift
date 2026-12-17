import Foundation
import Habits
import NutritionCore
import SwiftData
import UserNotifications

/// Local reminders for meals, water and weigh-ins (FR-017, data-model.md `ReminderSettings`).
///
/// The scheduler rebuilds the whole set of pending reminders for the next 7 days from the diary.
/// Meal reminders use the usual logging time of each slot (`ReminderModel`) and are skipped when
/// the slot is already logged today. Nothing is scheduled without notification permission.
@MainActor
final class ReminderScheduler {
    static let mealPrefix = "meal-"
    static let waterPrefix = "water-"
    static let weighInIdentifier = "weigh-in"
    /// Fixed water reminder times, in minutes since local midnight (11:00, 16:00, 20:30).
    static let waterMinutes = [11 * 60, 16 * 60, 20 * 60 + 30]
    static let planDays = 7
    static let historyDays = 28
    static let defaultWaterTargetMl = 2000

    /// The water tracker setting (App Group defaults, defaults to on). Off means no water reminders.
    private var waterTrackerEnabled: Bool {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
            .object(forKey: AppDependencies.waterTrackerEnabledKey) as? Bool ?? true
    }

    private let context: ModelContext
    private let calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar
    }

    /// The singleton settings row, created on first use (data-model.md `ReminderSettings`).
    static func settings(in context: ModelContext) throws -> ReminderSettings {
        if let existing = try context.fetch(FetchDescriptor<ReminderSettings>()).first {
            return existing
        }
        let created = ReminderSettings()
        context.insert(created)
        try context.save()
        return created
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asks for alert and sound permission. Returns `true` when granted.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Removes today's pending meal reminder for `slot`, because that meal has just been logged.
    /// Uses the same identifiers as the planner, so no diary access is needed.
    static func cancelToday(slot: MealSlot, now: Date = .now, calendar: Calendar = .current) {
        let zeroMinutes = Dictionary(uniqueKeysWithValues: MealSlot.allCases.map { ($0, 0) })
        let identifiers = ReminderModel.plan(
            days: 1, from: calendar.startOfDay(for: now), usualMinutes: zeroMinutes,
            loggedSlotsToday: [], calendar: calendar
        )
        .filter { $0.slot == slot }
        .map(\.identifier)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// Replaces every pending Svotao reminder with a fresh plan for the next 7 days.
    func reschedule(now: Date = .now) async {
        let status = await Self.authorizationStatus()
        guard [.authorized, .provisional, .ephemeral].contains(status) else { return }
        guard let settings = try? Self.settings(in: context) else { return }

        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let stale = pending.filter {
            $0.hasPrefix(Self.mealPrefix) || $0.hasPrefix(Self.waterPrefix) || $0 == Self.weighInIdentifier
        }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        var requests: [UNNotificationRequest] = []
        if settings.mealRemindersEnabled {
            requests += mealRequests(now: now, settings: settings)
        }
        if settings.waterRemindersEnabled && waterTrackerEnabled {
            requests += waterRequests(now: now, settings: settings)
        }
        if let weekday = settings.weighInWeekday, let minute = settings.weighInMinute,
            !isQuiet(minute: minute, settings: settings)
        {
            requests.append(weighInRequest(weekday: weekday, minute: minute))
        }
        for request in requests {
            try? await center.add(request)
        }
    }

    // MARK: - Meals

    private func mealRequests(now: Date, settings: ReminderSettings) -> [UNNotificationRequest] {
        let today = calendar.startOfDay(for: now)
        guard let since = calendar.date(byAdding: .day, value: -Self.historyDays, to: today) else { return [] }
        let entries = (try? context.fetch(FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.loggedAt >= since }))) ?? []
        let items = entries.map {
            LoggedItem(
                key: $0.food?.id.uuidString ?? $0.recipe?.id.uuidString ?? "",
                mealSlot: $0.mealSlot, loggedAt: $0.loggedAt)
        }

        var usual: [MealSlot: Int] = [:]
        for slot in MealSlot.allCases {
            if let minute = ReminderModel.usualMinute(
                for: slot, items: items, now: now, calendar: calendar, windowDays: Self.historyDays)
            {
                usual[slot] = minute
            }
        }
        let loggedToday = Set(items.filter { $0.loggedAt >= today }.map(\.mealSlot))
        let planned = ReminderModel.plan(
            days: Self.planDays, from: now, usualMinutes: usual,
            loggedSlotsToday: loggedToday, calendar: calendar)

        return planned.compactMap { reminder in
            guard !isQuiet(minute: minuteOfDay(reminder.fireDate), settings: settings) else { return nil }
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let content = UNMutableNotificationContent()
            content.title = "Svotao"
            content.body = Self.mealBody(for: reminder.slot)
            content.sound = .default
            return UNNotificationRequest(
                identifier: reminder.identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
        }
    }

    private static func mealBody(for slot: MealSlot) -> String {
        switch slot {
        case .breakfast: String(localized: "È ora di registrare la colazione.")
        case .lunch: String(localized: "È ora di registrare il pranzo.")
        case .dinner: String(localized: "È ora di registrare la cena.")
        case .snack: String(localized: "Hai fatto uno spuntino? Registralo in Svotao.")
        }
    }

    // MARK: - Water

    /// Water reminders for the next 7 days. Today's are skipped once the water target is reached.
    private func waterRequests(now: Date, settings: ReminderSettings) -> [UNNotificationRequest] {
        let today = calendar.startOfDay(for: now)
        let targetMl = (try? TargetRepository(context: context).current(on: now)?.waterMl)
            ?? Self.defaultWaterTargetMl
        let waterToday = (try? DiaryRepository(context: context).totals(on: now).waterMl) ?? 0
        var requests: [UNNotificationRequest] = []

        for offset in 0..<Self.planDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            if offset == 0 && waterToday >= targetMl { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            for minute in Self.waterMinutes {
                guard !isQuiet(minute: minute, settings: settings),
                    let fireDate = calendar.date(byAdding: .minute, value: minute, to: day),
                    fireDate > now
                else { continue }
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let content = UNMutableNotificationContent()
                content.title = "Svotao"
                content.body = String(localized: "Bevi un bicchiere d'acqua? Tocca per registrare.")
                content.sound = .default
                let id = "\(Self.waterPrefix)\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)-\(minute)"
                requests.append(UNNotificationRequest(
                    identifier: id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
            }
        }
        return requests
    }

    // MARK: - Weigh-in

    /// Weekly weigh-in reminder. `weekday` uses ReminderSettings numbering: 1 = Monday … 7 = Sunday.
    private func weighInRequest(weekday: Int, minute: Int) -> UNNotificationRequest {
        // Calendar numbering: 1 = Sunday … 7 = Saturday.
        let calendarWeekday = weekday == 7 ? 1 : weekday + 1
        var components = DateComponents()
        components.weekday = calendarWeekday
        components.hour = minute / 60
        components.minute = minute % 60
        let content = UNMutableNotificationContent()
        content.title = "Svotao"
        content.body = String(localized: "È il giorno della pesata. Registra il peso.")
        content.sound = .default
        return UNNotificationRequest(
            identifier: Self.weighInIdentifier, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true))
    }

    // MARK: - Quiet hours

    private func minuteOfDay(_ date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Whether `minute` falls inside the quiet hours. The window may cross midnight (22:00–07:00).
    private func isQuiet(minute: Int, settings: ReminderSettings) -> Bool {
        let start = settings.quietStartMinute
        let end = settings.quietEndMinute
        if start == end { return false }
        return start < end
            ? (minute >= start && minute < end)
            : (minute >= start || minute < end)
    }
}
