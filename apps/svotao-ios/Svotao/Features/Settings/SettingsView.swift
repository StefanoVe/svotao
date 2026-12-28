import SwiftData
import SwiftUI
import WidgetKit

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]
    @Query private var reminderRows: [ReminderSettings]
    @Query private var recurringMeals: [RecurringMeal]
    @Query private var profiles: [Profile]
    @AppStorage(AppDependencies.yazioSearchEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var yazioEnabled = true
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true
    @AppStorage(AppDependencies.assistantEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var assistantEnabled = false
    @AppStorage(AppDependencies.bridgeAddressKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var bridgeAddress = ""

    var body: some View {
        List {
            targetSection
            dailySection
            connectionsSection
            dataSection
            helpSection
            debugSection
        }
        .diaryScreenStyle()
        .navigationTitle("Impostazioni")
        .navigationBarTitleDisplayMode(.large)
    }

    private var currentTarget: TargetSet? {
        targets.first { $0.effectiveFrom <= .now }
    }

    private var targetSection: some View {
        Section {
            NavigationLink {
                TargetsView()
            } label: {
                SettingsTargetsCard(target: currentTarget)
            }
            .accessibilityIdentifier("settings.targets")
            if let target = currentTarget {
                TargetAmountTilesView(kcalTarget: target.kcal, proteinG: target.proteinG, carbsG: target.carbsG, fatG: target.fatG)
            }
        }
    }

    private var dailySection: some View {
        Section {
            NavigationLink {
                RemindersSettingsView()
            } label: {
                SettingsRow("Promemoria", detail: remindersDetail, systemImage: "bell.fill")
            }
            .accessibilityIdentifier("settings.reminders")
            NavigationLink {
                RecurringMealList()
            } label: {
                SettingsRow("Pasti ricorrenti", detail: recurringDetail, systemImage: "repeat")
            }
            .accessibilityIdentifier("settings.recurring")
            Toggle(isOn: $waterEnabled) {
                SettingsRow(
                    "Tracker dell'acqua",
                    detail: String(localized: "Nel diario, negli obiettivi, nei promemoria e nel widget."),
                    systemImage: "drop.fill")
            }
            .accessibilityIdentifier("settings.water")
            .onChange(of: waterEnabled) { _, _ in
                WidgetCenter.shared.reloadAllTimelines()
                Task { await ReminderScheduler(context: context).reschedule() }
            }
        } header: {
            Text("Ogni giorno")
        }
    }

    private var connectionsSection: some View {
        Section {
            NavigationLink {
                HealthSettingsView()
            } label: {
                SettingsRow("Salute", detail: healthDetail, systemImage: "heart.fill")
            }
            .accessibilityIdentifier("settings.health")
            NavigationLink {
                ClaudeAssistantSettingsView()
            } label: {
                SettingsRow("Assistente Claude", detail: assistantDetail, systemImage: "text.bubble.fill")
            }
            .accessibilityIdentifier("settings.assistant")
            Toggle(isOn: $yazioEnabled) {
                SettingsRow(
                    "Cerca anche su YAZIO",
                    detail: String(localized: "Fonte non ufficiale. Riceve solo il testo cercato o il codice a barre."),
                    systemImage: "magnifyingglass")
            }
            .accessibilityIdentifier("settings.yazio")
        } header: {
            Text("Collegamenti")
        }
    }

    private var dataSection: some View {
        Section {
            NavigationLink {
                DataPortabilityView()
            } label: {
                SettingsRow("Backup e importazione", systemImage: "square.and.arrow.up.on.square.fill")
            }
            .accessibilityIdentifier("settings.backup")
            NavigationLink {
                EraseAllView(eraseHealthData: { try? await HealthService.shared.deleteAllSvotaoSamples() })
            } label: {
                SettingsRow("Cancella tutti i dati", systemImage: "trash.fill", tint: .red)
            }
            .accessibilityIdentifier("settings.erase")
        } header: {
            Text("I tuoi dati")
        }
    }

    private var helpSection: some View {
        Section {
            NavigationLink {
                RingsLegendView()
            } label: {
                SettingsRow("Anelli del widget", systemImage: "circle.circle")
            }
            .accessibilityIdentifier("settings.rings")
            NavigationLink {
                AboutView()
            } label: {
                SettingsRow("Informazioni", detail: String(localized: "Versione \(appVersion)"), systemImage: "info")
            }
            .accessibilityIdentifier("settings.about")
        } header: {
            Text("Aiuto")
        }
    }

    @ViewBuilder
    private var debugSection: some View {
        #if DEBUG
        Section {
            NavigationLink {
                DebugMenuView()
            } label: {
                SettingsRow("Debug", systemImage: "hammer.fill")
            }
            .accessibilityIdentifier("settings.debug")
        } header: {
            Text("Sviluppo")
        }
        #endif
    }

    private var remindersDetail: String {
        let names = enabledReminderNames
        guard !names.isEmpty else { return String(localized: "Disattivati") }
        return names.formatted(.list(type: .and))
    }

    private var enabledReminderNames: [String] {
        guard let settings = reminderRows.first else { return [] }
        var names: [String] = []
        if settings.mealRemindersEnabled {
            names.append(String(localized: "Pasti"))
        }
        if settings.waterRemindersEnabled && waterEnabled {
            names.append(String(localized: "Acqua"))
        }
        if settings.weighInWeekday != nil {
            names.append(String(localized: "Peso"))
        }
        return names
    }

    private var recurringDetail: String {
        let activeCount = recurringMeals.filter(\.isActive).count
        switch activeCount {
        case 0: return String(localized: "Nessuno")
        case 1: return String(localized: "1 attivo")
        default: return String(localized: "\(activeCount) attivi")
        }
    }

    private var healthDetail: String {
        profiles.first?.healthKitEnabled == true ? String(localized: "Collegata") : String(localized: "Non collegata")
    }

    private var assistantDetail: String {
        guard assistantEnabled else { return String(localized: "Disattivato") }
        let isBridgeBlank = bridgeAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return isBridgeBlank ? String(localized: "Da configurare") : String(localized: "Attivo")
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
