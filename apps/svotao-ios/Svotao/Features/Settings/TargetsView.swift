import NutritionCore
import SwiftData
import SwiftUI

/// Target editor (T032, FR-002). Saving stores a manual TargetSet effective today.
struct TargetsView: View {
    @Environment(\.modelContext) private var context
    @State private var kcal = 0
    @State private var proteinG = 0
    @State private var carbsG = 0
    @State private var fatG = 0
    @State private var waterMl = 2000
    @State private var source: TargetSource = .computed
    @State private var canRestore = false
    @State private var feedback: InlineFeedback?
    @State private var confirmBelowFloor = false
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    private var repo: TargetRepository { TargetRepository(context: context) }

    /// The hidden water target is not validated; it is still saved with the stored value.
    private var valuesAreValid: Bool {
        kcal >= 0 && proteinG >= 0 && carbsG >= 0 && fatG >= 0 && (!waterEnabled || waterMl > 0)
    }

    private var macrosConsistent: Bool {
        TargetCalculator.macrosAreConsistent(kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Origine", value: sourceName)
            }
            Section {
                intField("Calorie", value: $kcal, unit: "kcal", minimum: 0)
                intField("Proteine", value: $proteinG, unit: "g", minimum: 0)
                intField("Carboidrati", value: $carbsG, unit: "g", minimum: 0)
                intField("Grassi", value: $fatG, unit: "g", minimum: 0)
                if waterEnabled {
                    intField("Acqua", value: $waterMl, unit: "ml", minimum: 1)
                }
            } header: {
                Text("Obiettivi giornalieri")
            } footer: {
                if kcal < TargetSet.kcalFloor {
                    Text("Sotto \(TargetSet.kcalFloor) kcal serve una conferma esplicita.")
                }
            }
            if !macrosConsistent {
                Section {
                    HStack {
                        Label {
                            Text("Macronutrienti non in linea con le calorie.")
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(Color("Warning"))
                        }
                        Spacer()
                        InfoButton("Le calorie dei macronutrienti non corrispondono alle calorie totali (tolleranza ±5%).")
                    }
                }
            }
            Section {
                Button("Salva obiettivi") { requestSave() }
                    .disabled(!valuesAreValid)
                Button("Ripristina calcolo automatico") { restoreAutomatic() }
                    .disabled(!canRestore || source == .computed)
            }
        }
        .inlineFeedback($feedback)
        .navigationTitle("Obiettivi")
        .onAppear(perform: load)
        .alert("Obiettivo sotto \(TargetSet.kcalFloor) kcal", isPresented: $confirmBelowFloor) {
            Button("Confermo") { save(belowFloorConfirmed: true) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Un obiettivo sotto \(TargetSet.kcalFloor) kcal può non essere adeguato. Confermi comunque?")
        }
    }

    private var sourceName: String {
        switch source {
        case .computed: String(localized: "Calcolo automatico")
        case .manual: String(localized: "Manuale")
        case .adaptiveProposal: String(localized: "Proposta adattiva")
        }
    }

    @ViewBuilder
    private func intField(_ title: LocalizedStringKey, value: Binding<Int>, unit: String, minimum: Int) -> some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: value, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(.secondary)
            }
        }
        FieldError(value.wrappedValue < minimum
                   ? "Inserisci un valore di almeno \(minimum) \(unit)."
                   : nil)
    }

    private func load() {
        do {
            if let current = try repo.current() {
                kcal = current.kcal
                proteinG = current.proteinG
                carbsG = current.carbsG
                fatG = current.fatG
                waterMl = current.waterMl
                source = current.source
            }
            canRestore = try repo.profile() != nil && repo.latestWeight() != nil
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    /// Below the floor the user must confirm first (data-model.md `TargetSet.belowFloorConfirmed`).
    private func requestSave() {
        if kcal < TargetSet.kcalFloor {
            confirmBelowFloor = true
        } else {
            save(belowFloorConfirmed: false)
        }
    }

    private func save(belowFloorConfirmed: Bool) {
        // Only kcal and the macros are read by `save`; bmr and tdee are not stored.
        let targets = ComputedTargets(
            kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG,
            bmr: 0, tdee: 0, flooredAt1200: false)
        do {
            try repo.save(targets, source: .manual, from: .now,
                          belowFloorConfirmed: belowFloorConfirmed, waterMl: waterMl)
            feedback = InlineFeedback(message: String(localized: "Obiettivi salvati."), kind: .info)
            load()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    /// Replaces today's override with the computed targets. `recomputeIfAutomatic` is not used here:
    /// it returns early while the current TargetSet is not `computed`, which is the case after a manual save.
    private func restoreAutomatic() {
        do {
            guard let profile = try repo.profile(), let weight = try repo.latestWeight() else { return }
            let input = TargetInput(
                sex: Sex(rawValue: profile.sexRaw) ?? .female, birthDate: profile.birthDate,
                heightCm: profile.heightCm, weightKg: weight.kg,
                activityLevel: ActivityLevel(rawValue: profile.activityLevelRaw) ?? .sedentary,
                goal: Goal(rawValue: profile.goalRaw) ?? .maintain, weeklyRateKg: profile.weeklyRateKg)
            try repo.save(TargetCalculator.compute(input, now: .now), source: .computed, from: .now,
                          waterMl: waterMl)
            feedback = InlineFeedback(message: String(localized: "Calcolo automatico ripristinato."), kind: .info)
            load()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}
