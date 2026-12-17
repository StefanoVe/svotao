import SwiftData
import SwiftUI
import UserNotifications

/// Reminder toggles, the weigh-in time and quiet hours (FR-017). Permission is requested only
/// when the user turns a reminder on.
struct RemindersSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsRows: [ReminderSettings]
    @State private var authorization: UNAuthorizationStatus = .notDetermined
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    var body: some View {
        Group {
            if let settings = settingsRows.first {
                RemindersForm(settings: settings, waterEnabled: waterEnabled, authorization: $authorization, onChange: reschedule)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Promemoria")
        .task {
            if settingsRows.isEmpty {
                _ = try? ReminderScheduler.settings(in: context)
            }
            authorization = await ReminderScheduler.authorizationStatus()
        }
    }

    private func reschedule() {
        Task { await ReminderScheduler(context: context).reschedule() }
    }
}

private struct RemindersForm: View {
    @Bindable var settings: ReminderSettings
    let waterEnabled: Bool
    @Binding var authorization: UNAuthorizationStatus
    var onChange: () -> Void

    var body: some View {
        Form {
            if !isAllowed {
                Section {
                    Label {
                        Text("Le notifiche sono disattivate per Svotao.")
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Color("Warning"))
                    }
                    .font(.footnote)
                    Button("Consenti notifiche") {
                        Task {
                            _ = await ReminderScheduler.requestPermission()
                            authorization = await ReminderScheduler.authorizationStatus()
                            onChange()
                        }
                    }
                }
            }

            Section {
                Toggle("Promemoria pasti", isOn: $settings.mealRemindersEnabled)
                    .onChange(of: settings.mealRemindersEnabled) { _, on in enableIfNeeded(on) }
                if waterEnabled {
                    Toggle("Promemoria acqua", isOn: $settings.waterRemindersEnabled)
                        .onChange(of: settings.waterRemindersEnabled) { _, on in enableIfNeeded(on) }
                }
            } header: {
                HStack {
                    Text("Pasti e acqua")
                    InfoButton("I pasti usano l'orario in cui di solito li registri. Un promemoria non arriva se il pasto è già registrato.")
                }
            } footer: {
                Text("Non arriva se il pasto è già registrato.")
            }

            Section {
                Toggle("Promemoria peso", isOn: weighInEnabled)
                    .onChange(of: settings.weighInWeekday) { _, _ in onChange() }
                if settings.weighInWeekday != nil {
                    Picker("Giorno", selection: weighInWeekdayBinding) {
                        ForEach(1...7, id: \.self) { Text(Self.weekdayName($0)).tag($0) }
                    }
                    DatePicker("Ora", selection: minuteBinding(get: { settings.weighInMinute ?? 7 * 60 }, set: { settings.weighInMinute = $0 }),
                               displayedComponents: .hourAndMinute)
                }
            }

            Section {
                DatePicker("Inizio", selection: minuteBinding(get: { settings.quietStartMinute }, set: { settings.quietStartMinute = $0 }),
                           displayedComponents: .hourAndMinute)
                DatePicker("Fine", selection: minuteBinding(get: { settings.quietEndMinute }, set: { settings.quietEndMinute = $0 }),
                           displayedComponents: .hourAndMinute)
            } header: {
                Text("Orario silenzioso")
            } footer: {
                Text("Nessun promemoria arriva in questa fascia.")
            }
        }
        .onChange(of: settings.quietStartMinute) { _, _ in onChange() }
        .onChange(of: settings.quietEndMinute) { _, _ in onChange() }
    }

    private var isAllowed: Bool {
        [.authorized, .provisional, .ephemeral].contains(authorization)
    }

    /// Asks for permission the first time a reminder is switched on, then reschedules.
    private func enableIfNeeded(_ on: Bool) {
        Task {
            if on && authorization == .notDetermined {
                _ = await ReminderScheduler.requestPermission()
                authorization = await ReminderScheduler.authorizationStatus()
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

    /// Bridges a minutes-since-midnight value to the `Date` a `DatePicker` expects.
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
