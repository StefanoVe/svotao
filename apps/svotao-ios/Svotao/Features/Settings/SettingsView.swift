import SwiftUI

/// Settings root. RootView wraps it in a NavigationStack.
struct SettingsView: View {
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
                Toggle("Tracker dell'acqua", isOn: $waterEnabled)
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
