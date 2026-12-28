import SwiftData
import SwiftUI

private enum HealthNotice: Equatable {
    case disconnected(String)
    case failure(String)

    var message: String {
        switch self {
        case .disconnected(let text), .failure(let text): text
        }
    }

    var systemImage: String {
        switch self {
        case .disconnected: "info.circle"
        case .failure: "exclamationmark.triangle"
        }
    }

    var tint: Color {
        switch self {
        case .disconnected: .secondary
        case .failure: Color("Warning")
        }
    }
}

struct HealthSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @State private var busy = false
    @State private var notice: HealthNotice?

    private var profile: Profile? { profiles.first }
    private var enabled: Bool { profile?.healthKitEnabled ?? false }

    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(get: { enabled }, set: setEnabled)) {
                    HStack(spacing: 12) {
                        SettingsRow(
                            "Collega a Salute",
                            detail: HealthService.shared.statusText(enabled: enabled),
                            systemImage: "heart.fill")
                        Spacer(minLength: 0)
                        if busy {
                            ProgressView()
                        }
                    }
                }
                .disabled(profile == nil || busy || !HealthService.shared.isAvailable)
                if profile == nil {
                    SettingsNotice(
                        String(localized: "Completa il profilo per collegare Salute."),
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        tint: .secondary)
                }
                if let notice {
                    SettingsNotice(notice.message, systemImage: notice.systemImage, tint: notice.tint)
                }
            }

            Section {
                Toggle(isOn: Binding(
                    get: { profile?.useActiveEnergy ?? false },
                    set: setUseActiveEnergy)
                ) {
                    SettingsRow(
                        "Usa calorie attive",
                        detail: String(localized: "Le calorie bruciate aumentano l'obiettivo del giorno."),
                        systemImage: "flame.fill")
                }
                .disabled(!enabled || busy)
            }

            Section {
                SettingsRow(
                    "Scrive", detail: String(localized: "Pasti (calorie e macronutrienti) e peso."),
                    systemImage: "square.and.arrow.up.fill")
                SettingsRow(
                    "Legge", detail: String(localized: "Peso e, se attive, calorie attive."),
                    systemImage: "square.and.arrow.down.fill")
            } header: {
                Text("Cosa condivide")
            } footer: {
                Text("Nessun dato esce dal dispositivo.")
            }
        }
        .diaryScreenStyle()
        .navigationTitle("Salute")
        .onChange(of: notice) { _, newNotice in
            guard let newNotice else { return }
            AccessibilityNotification.Announcement(newNotice.message).post()
        }
    }

    private func setEnabled(_ on: Bool) {
        guard profile != nil else { return }
        guard on else {
            do {
                try HealthService.shared.setEnabled(false, in: context)
                notice = .disconnected(String(localized: "Svotao non legge né scrive più in Salute. I dati già scritti restano in Salute: puoi rimuoverli da Cancella tutti i dati."))
            } catch {
                notice = .failure(error.localizedDescription)
            }
            return
        }
        busy = true
        Task {
            let requested = await HealthService.shared.requestAuthorization()
            busy = false
            guard requested else {
                notice = .failure(String(localized: "Salute non è disponibile su questo dispositivo."))
                return
            }
            do {
                try HealthService.shared.setEnabled(true, in: context)
                HealthBootstrap.start(container: context.container)
                notice = nil
            } catch {
                notice = .failure(error.localizedDescription)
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
            notice = .failure(error.localizedDescription)
        }
    }
}
