import SwiftData
import SwiftUI
import UserNotifications

struct EraseAllView: View {
    var eraseHealthData: (() async -> Void)?

    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    @State private var askingFirst = false
    @State private var askingSecond = false
    @State private var isErasing = false
    @State private var feedback: InlineFeedback?

    init(eraseHealthData: (() async -> Void)? = nil) {
        self.eraseHealthData = eraseHealthData
    }

    private var healthEnabled: Bool { profiles.first?.healthKitEnabled ?? false }

    var body: some View {
        Form {
            Section {
                Button("Cancella tutti i dati…", role: .destructive) {
                    askingFirst = true
                }
                .disabled(isErasing)
            } footer: {
                Text("Elimina diario, alimenti, ricette, obiettivi, pesi, promemoria e impostazioni, comprese le copie non esportate. Non si può annullare. I dati di altre app in Salute non vengono toccati.")
            }
        }
        .inlineFeedback($feedback)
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
    }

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
                feedback = InlineFeedback(message: "Tutti i dati sono stati cancellati.", kind: .info)
            } catch {
                feedback = InlineFeedback(message: "Operazione non riuscita: \(error.localizedDescription)")
            }
        }
    }

    private func wipe() throws {
        do {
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

        BridgeCredentialStore().delete()
        let sharedDefaults = UserDefaults(suiteName: PersistenceController.appGroupIdentifier)
        sharedDefaults?.removeObject(forKey: AppDependencies.assistantEnabledKey)
        sharedDefaults?.removeObject(forKey: AppDependencies.bridgeAddressKey)

        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("svotao.") {
            defaults.removeObject(forKey: key)
        }
    }
}
