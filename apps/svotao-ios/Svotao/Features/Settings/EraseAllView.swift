import SwiftData
import SwiftUI
import UserNotifications

/// "Cancella tutti i dati" (T075, FR-029, US6-2). Two confirmations; the second one asks about Health
/// when the Health integration is on.
struct EraseAllView: View {
    /// Deletes Svotao's meal correlations and weights in Health by their sync identifiers (T081, T082).
    /// Provided by the Health feature. It runs only when the user agrees, before the local store is
    /// deleted, because it may need the entries' sync data.
    var eraseHealthData: (() async -> Void)?

    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    @State private var askingFirst = false
    @State private var askingSecond = false
    @State private var isErasing = false
    @State private var erased = false
    @State private var errorText: String?

    init(eraseHealthData: (() async -> Void)? = nil) {
        self.eraseHealthData = eraseHealthData
    }

    private var healthEnabled: Bool { profiles.first?.healthKitEnabled ?? false }

    var body: some View {
        Form {
            Section {
                if erased {
                    Label("Tutti i dati sono stati cancellati.", systemImage: "checkmark.circle")
                }
                Button("Cancella tutti i dati…", role: .destructive) {
                    askingFirst = true
                }
                .disabled(isErasing)
            } footer: {
                Text("Elimina diario, alimenti, ricette, obiettivi, pesi, promemoria e impostazioni, comprese le copie non esportate. Non si può annullare. I dati di altre app in Salute non vengono toccati.")
            }
        }
        .navigationTitle("Cancella dati")
        .alert("Cancellare tutti i dati?", isPresented: $askingFirst) {
            Button("Annulla", role: .cancel) {}
            Button("Continua", role: .destructive) { openSecondStep() }
        } message: {
            Text("Il diario, gli alimenti e le impostazioni di Svotao verranno eliminati.")
        }
        .confirmationDialog(
            healthEnabled ? "Rimuovere anche i dati scritti in Salute?" : "Ultima conferma",
            isPresented: $askingSecond, titleVisibility: .visible
        ) {
            if healthEnabled {
                Button("Sì, cancella anche in Salute", role: .destructive) { erase(alsoHealth: true) }
                Button("No, cancella solo in Svotao", role: .destructive) { erase(alsoHealth: false) }
            } else {
                Button("Cancella tutto", role: .destructive) { erase(alsoHealth: false) }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(healthEnabled
                ? "Svotao cancella anche le calorie e i pesi che ha scritto in Salute. I dati di altre app non vengono toccati."
                : "Questa azione non si può annullare.")
        }
        .alert("Operazione non riuscita", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    /// Two alerts presented one after the other need a short pause, or SwiftUI drops the second.
    private func openSecondStep() {
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            askingSecond = true
        }
    }

    private func erase(alsoHealth: Bool) {
        isErasing = true
        Task {
            defer { isErasing = false }
            do {
                if alsoHealth, let eraseHealthData {
                    await eraseHealthData()
                }
                try wipe()
                erased = true
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    /// Deletes the store, pending notifications and the `svotao.` settings.
    private func wipe() throws {
        do {
            // Dependents first: Food and Recipe refuse deletion while diary entries reference them.
            for entry in try context.fetch(FetchDescriptor<DiaryEntry>()) {
                context.delete(entry)
            }
            for ingredient in try context.fetch(FetchDescriptor<RecipeIngredient>()) {
                context.delete(ingredient)
            }
            for recipe in try context.fetch(FetchDescriptor<Recipe>()) {
                context.delete(recipe)
            }
            for food in try context.fetch(FetchDescriptor<Food>()) {
                context.delete(food)
            }
            for model in SvotaoSchema.models {
                try context.delete(model: model)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()

        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("svotao.") {
            defaults.removeObject(forKey: key)
        }
    }
}
