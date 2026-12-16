import SwiftData
import SwiftUI

/// Health settings (FR-032 – FR-035). Enabling asks for the HealthKit permissions. Denying them, or
/// turning Health off, leaves the rest of the app working.
struct HealthSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @State private var busy = false
    @State private var message: String?

    private var profile: Profile? { profiles.first }
    private var enabled: Bool { profile?.healthKitEnabled ?? false }

    var body: some View {
        Form {
            Section {
                Toggle("Collega ad Salute", isOn: Binding(get: { enabled }, set: setEnabled))
                    .disabled(profile == nil || busy || !HealthService.shared.isAvailable)
                Toggle("Usa calorie attive", isOn: Binding(
                    get: { profile?.useActiveEnergy ?? false },
                    set: setUseActiveEnergy))
                    .disabled(!enabled || busy)
            } header: {
                Text("Salute")
            } footer: {
                Text(footerText)
            }

            if profile == nil {
                Section {
                    Text("Completa il profilo per collegare Salute.")
                        .foregroundStyle(.secondary)
                }
            }

            if let message {
                Section {
                    Text(message).font(.footnote)
                }
            }
        }
        .navigationTitle("Salute")
    }

    private var footerText: String {
        let status = HealthService.shared.statusText(enabled: enabled)
        let info = String(localized: "Svotao scrive in Salute pasti (calorie e macronutrienti) e peso. Legge peso e, se attivi, calorie attive. Nessun dato esce dal dispositivo.")
        return "\(status)\n\(info)"
    }

    private func setEnabled(_ on: Bool) {
        guard profile != nil else { return }
        guard on else {
            do {
                try HealthService.shared.setEnabled(false, in: context)
                message = String(localized: "Svotao non legge né scrive più in Salute. I dati già scritti restano in Salute: puoi rimuoverli da Cancella tutti i dati.")
            } catch {
                message = error.localizedDescription
            }
            return
        }
        busy = true
        Task {
            let requested = await HealthService.shared.requestAuthorization()
            busy = false
            guard requested else {
                message = String(localized: "Salute non è disponibile su questo dispositivo.")
                return
            }
            do {
                try HealthService.shared.setEnabled(true, in: context)
                HealthBootstrap.start(container: context.container)
                message = nil
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func setUseActiveEnergy(_ on: Bool) {
        guard let profile else { return }
        profile.useActiveEnergy = on
        profile.updatedAt = .now
        do {
            try context.save()
        } catch {
            message = error.localizedDescription
        }
    }
}
