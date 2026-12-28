import SwiftData
import SwiftUI
import UIKit
import UserNotifications

struct RemindersSettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var settingsRows: [ReminderSettings]
    @State private var authorization: UNAuthorizationStatus?
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    var body: some View {
        Group {
            if let settings = settingsRows.first {
                RemindersForm(
                    settings: settings,
                    waterEnabled: waterEnabled,
                    authorization: authorization,
                    refreshAuthorization: refreshAuthorization,
                    onChange: reschedule)
            } else {
                loadingView
            }
        }
        .navigationTitle("Promemoria")
        .task {
            if settingsRows.isEmpty {
                _ = try? ReminderScheduler.settings(in: context)
            }
            authorization = await ReminderScheduler.authorizationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshAuthorization() }
        }
    }

    private var loadingView: some View {
        ZStack {
            DiaryHeaderBackground()
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refreshAuthorization() async {
        let status = await ReminderScheduler.authorizationStatus()
        guard status != authorization else { return }
        let previous = authorization
        authorization = status
        if previous != nil { reschedule() }
    }

    private func reschedule() {
        Task { await ReminderScheduler(context: context).reschedule() }
    }
}

private struct RemindersForm: View {
    @Bindable var settings: ReminderSettings
    let waterEnabled: Bool
    let authorization: UNAuthorizationStatus?
    let refreshAuthorization: () async -> Void
    let onChange: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            notificationSection
            mealsAndWaterSection
            weighInSection
            quietHoursSection
        }
        .diaryScreenStyle()
        .onChange(of: settings.quietStartMinute) { _, _ in onChange() }
        .onChange(of: settings.quietEndMinute) { _, _ in onChange() }
    }

    @ViewBuilder
    private var notificationSection: some View {
        if let authorization, authorization == .denied || (authorization == .notDetermined && hasActiveReminder) {
            Section {
                SettingsNotice(String(localized: "Le notifiche sono disattivate per Svotao."))
                if authorization == .denied {
                    Button(action: openSystemSettings) {
                        SettingsActionLabel("Apri Impostazioni", systemImage: "gearshape.fill")
                    }
                } else {
                    Button(action: requestPermission) {
                        SettingsActionLabel("Consenti notifiche", systemImage: "bell.badge.fill")
                    }
                }
            }
        }
    }

    private var mealsAndWaterSection: some View {
        Section {
            Toggle(isOn: $settings.mealRemindersEnabled) {
                SettingsRow(
                    "Promemoria pasti", detail: String(localized: "Non arriva se il pasto è già registrato."), systemImage: "fork.knife")
            }
            .onChange(of: settings.mealRemindersEnabled) { _, on in enableIfNeeded(on) }
            if waterEnabled {
                Toggle(isOn: $settings.waterRemindersEnabled) {
                    SettingsRow("Promemoria acqua", systemImage: "drop.fill")
                }
                .onChange(of: settings.waterRemindersEnabled) { _, on in enableIfNeeded(on) }
            }
        } header: {
            HStack {
                Text("Pasti e acqua")
                InfoButton("I pasti usano l'orario in cui di solito li registri. Un promemoria non arriva se il pasto è già registrato.")
            }
        }
    }

    private var weighInSection: some View {
        Section {
            Toggle(isOn: weighInEnabled) {
                SettingsRow("Promemoria peso", systemImage: "scalemass.fill")
            }
            .onChange(of: settings.weighInWeekday) { _, _ in onChange() }
            if settings.weighInWeekday != nil {
                Picker("Giorno", selection: weighInWeekdayBinding) {
                    ForEach(1...7, id: \.self) { Text(Self.weekdayName($0)).tag($0) }
                }
                DatePicker(
                    "Ora",
                    selection: minuteBinding(get: { settings.weighInMinute ?? 7 * 60 }, set: { settings.weighInMinute = $0 }),
                    displayedComponents: .hourAndMinute
                )
                .onChange(of: settings.weighInMinute) { _, _ in onChange() }
            }
        }
    }

    private var quietHoursSection: some View {
        Section {
            DatePicker(
                selection: minuteBinding(get: { settings.quietStartMinute }, set: { settings.quietStartMinute = $0 }),
                displayedComponents: .hourAndMinute
            ) {
                SettingsRow("Inizio", systemImage: "moon.fill")
            }
            DatePicker(
                selection: minuteBinding(get: { settings.quietEndMinute }, set: { settings.quietEndMinute = $0 }),
                displayedComponents: .hourAndMinute
            ) {
                SettingsRow("Fine", systemImage: "sun.max.fill")
            }
        } header: {
            Text("Orario silenzioso")
        } footer: {
            Text("Nessun promemoria arriva in questa fascia.")
        }
    }

    private var hasActiveReminder: Bool {
        settings.mealRemindersEnabled
            || (waterEnabled && settings.waterRemindersEnabled)
            || settings.weighInWeekday != nil
    }

    private func requestPermission() {
        Task {
            _ = await ReminderScheduler.requestPermission()
            await refreshAuthorization()
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(url)
    }

    private func enableIfNeeded(_ on: Bool) {
        Task {
            if on {
                var status = authorization
                if status == nil { status = await ReminderScheduler.authorizationStatus() }
                if status == .notDetermined {
                    _ = await ReminderScheduler.requestPermission()
                    await refreshAuthorization()
                }
            }
            onChange()
        }
    }

    private var weighInEnabled: Binding<Bool> {
        Binding(
            get: { settings.weighInWeekday != nil },
            set: { on in
                settings.weighInWeekday = on ? 1 : nil
                settings.weighInMinute = on ? 7 * 60 : nil
                if on { enableIfNeeded(true) }
            })
    }

    private var weighInWeekdayBinding: Binding<Int> {
        Binding(
            get: { settings.weighInWeekday ?? 1 },
            set: { settings.weighInWeekday = $0 })
    }

    private func minuteBinding(get: @escaping () -> Int, set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding(
            get: {
                let minute = get()
                return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                set((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            })
    }

    private static func weekdayName(_ weekday: Int) -> String {
        let names = [
            String(localized: "Lunedì"), String(localized: "Martedì"), String(localized: "Mercoledì"),
            String(localized: "Giovedì"), String(localized: "Venerdì"), String(localized: "Sabato"),
            String(localized: "Domenica"),
        ]
        return names[weekday - 1]
    }
}
