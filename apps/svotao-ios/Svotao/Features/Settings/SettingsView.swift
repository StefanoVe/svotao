import SwiftData
import SwiftUI
import WidgetKit

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("search.yazioEnabled", store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var yazioEnabled = true
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    var body: some View {
        List {
            Section {
                NavigationLink {
                    TargetsView()
                } label: {
                    Label("Obiettivi", systemImage: "target")
                }
                NavigationLink {
                    RemindersSettingsView()
                } label: {
                    Label("Promemoria", systemImage: "bell")
                }
                NavigationLink {
                    RecurringMealList()
                } label: {
                    Label("Pasti ricorrenti", systemImage: "repeat")
                }
            }

            Section {
                NavigationLink {
                    HealthSettingsView()
                } label: {
                    Label("Salute", systemImage: "heart")
                }
            }

            Section {
                NavigationLink {
                    RingsLegendView()
                } label: {
                    Label("Anelli del widget", systemImage: "circle.circle")
                }
            }

            Section {
                Toggle("Tracker dell'acqua", isOn: $waterEnabled)
                    .onChange(of: waterEnabled) { _, _ in
                        WidgetCenter.shared.reloadAllTimelines()
                        Task { await ReminderScheduler(context: context).reschedule() }
                    }
            } footer: {
                Text("Nasconde acqua dal diario, dagli obiettivi, dai promemoria e dal widget.")
            }

            Section {
                NavigationLink {
                    DataPortabilityView()
                } label: {
                    Label("Backup e importazione", systemImage: "square.and.arrow.up.on.square")
                }
                NavigationLink {
                    EraseAllView(eraseHealthData: { try? await HealthService.shared.deleteAllSvotaoSamples() })
                } label: {
                    Label("Cancella tutti i dati", systemImage: "trash")
                        .foregroundStyle(.red)
                }
                Toggle("Cerca anche su YAZIO", isOn: $yazioEnabled)
                NavigationLink {
                    ClaudeAssistantSettingsView()
                } label: {
                    Label("Assistente Claude", systemImage: "text.bubble")
                }
            } header: {
                Text("I tuoi dati")
            } footer: {
                Text("Fonte non ufficiale. Riceve solo il testo cercato o il codice a barre.")
            }

            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("Informazioni", systemImage: "info.circle")
                }
            }

            #if DEBUG
            Section("Sviluppo") {
                NavigationLink {
                    DebugMenuView()
                } label: {
                    Label("Debug", systemImage: "hammer")
                }
            }
            #endif
        }
        .navigationTitle("Impostazioni")
    }
}
