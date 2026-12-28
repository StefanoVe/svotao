import NutritionCore
import SwiftData
import SwiftUI

struct TargetsView: View {
    enum Field: Hashable {
        case kcal, protein, carbs, fat, water

        var identifier: String {
            switch self {
            case .kcal: "targets.kcal"
            case .protein: "targets.protein"
            case .carbs: "targets.carbs"
            case .fat: "targets.fat"
            case .water: "targets.water"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @State private var draft = TargetDraft(kcal: 0, proteinG: 0, carbsG: 0, fatG: 0, waterMl: 2000)
    @State private var saved: TargetDraft?
    @State private var source: TargetSource = .computed
    @State private var canRestore = false
    @State private var feedback: InlineFeedback?
    @State private var confirmBelowFloor = false
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    private var repo: TargetRepository { TargetRepository(context: context) }

    private var split: MacroSplit {
        MacroSplit(kcalTarget: draft.kcal, proteinG: draft.proteinG, carbsG: draft.carbsG, fatG: draft.fatG)
    }

    private var macroMismatchMessage: String {
        let difference = split.totalKcal - draft.kcal
        let total = split.totalKcal.formatted()
        let amount = abs(difference).formatted()
        if difference > 0 {
            return String(localized: "I macronutrienti danno \(total) kcal, \(amount) più dell'obiettivo.")
        }
        return String(localized: "I macronutrienti danno \(total) kcal, \(amount) meno dell'obiettivo.")
    }

    private var valuesAreValid: Bool {
        !waterEnabled || draft.waterMl > 0
    }

    private var canSave: Bool {
        valuesAreValid && draft != saved
    }

    private var macrosConsistent: Bool {
        TargetCalculator.macrosAreConsistent(
            kcal: draft.kcal, proteinG: draft.proteinG, carbsG: draft.carbsG, fatG: draft.fatG)
    }

    var body: some View {
        List {
            Section {
                TargetHeroView(kcal: $draft.kcal, split: split, sourceName: sourceName, focus: $focus)
                if draft.kcal < TargetSet.kcalFloor {
                    SettingsNotice(String(localized: "Sotto \(TargetSet.kcalFloor) kcal serve una conferma esplicita."))
                }
            }
            macroSection
            if waterEnabled {
                waterSection
            }
            Section {
                Button { restoreAutomatic() } label: {
                    SettingsActionLabel("Ripristina calcolo automatico", systemImage: "arrow.counterclockwise")
                }
                .disabled(!canRestore || source == .computed)
            }
        }
        .diaryScreenStyle()
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Group {
                if canSave && focus == nil {
                    SettingsPrimaryButton("Salva obiettivi", systemImage: "checkmark.circle.fill") { requestSave() }
                        .accessibilityIdentifier("targets.save")
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: canSave && focus == nil)
        }
        .inlineFeedback($feedback)
        .navigationTitle("Obiettivi")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(String(localized: "common.done", defaultValue: "Fine")) { focus = nil }
            }
        }
        .onAppear(perform: loadIfNeeded)
        .alert("Obiettivo sotto \(TargetSet.kcalFloor) kcal", isPresented: $confirmBelowFloor) {
            Button("Confermo") { save(belowFloorConfirmed: true) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Un obiettivo sotto \(TargetSet.kcalFloor) kcal può non essere adeguato. Confermi comunque?")
        }
    }

    private var macroSection: some View {
        Section {
            ForEach(MacroTarget.allCases, id: \.self) { macro in
                TargetAmountRow(
                    systemImage: macro.symbol,
                    tint: macro.color,
                    title: macro.localizedName,
                    detail: String(localized: "\(split.share(of: macro))% dell'obiettivo"),
                    value: binding(for: macro),
                    unit: "g",
                    field: field(for: macro),
                    focus: $focus)
            }
            if !macrosConsistent {
                HStack {
                    SettingsNotice(macroMismatchMessage)
                    Spacer(minLength: 8)
                    InfoButton("Le calorie dei macronutrienti non corrispondono alle calorie totali (tolleranza ±5%).")
                }
            }
        } header: {
            Text("Macronutrienti")
        }
    }

    private var waterSection: some View {
        Section {
            TargetAmountRow(
                systemImage: "drop.fill",
                title: String(localized: "Acqua"),
                value: $draft.waterMl,
                unit: "ml",
                field: .water,
                focus: $focus)
            FieldError(draft.waterMl < 1 ? String(localized: "Inserisci un valore di almeno 1 ml.") : nil)
        }
    }

    private var sourceName: String {
        switch source {
        case .computed: String(localized: "Calcolo automatico")
        case .manual: String(localized: "Manuale")
        case .adaptiveProposal: String(localized: "Proposta adattiva")
        }
    }

    private func binding(for macro: MacroTarget) -> Binding<Int> {
        switch macro {
        case .protein: $draft.proteinG
        case .carbs: $draft.carbsG
        case .fat: $draft.fatG
        }
    }

    private func field(for macro: MacroTarget) -> Field {
        switch macro {
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        }
    }

    private func loadIfNeeded() {
        guard saved == nil else { return }
        load()
    }

    private func load() {
        do {
            if let current = try repo.current() {
                let stored = TargetDraft(current)
                draft = stored
                saved = stored
                source = current.source
            }
            canRestore = try repo.profile() != nil && repo.latestWeight() != nil
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    private func requestSave() {
        if draft.kcal < TargetSet.kcalFloor {
            confirmBelowFloor = true
        } else {
            save(belowFloorConfirmed: false)
        }
    }

    private func save(belowFloorConfirmed: Bool) {
        focus = nil
        let targets = ComputedTargets(
            kcal: draft.kcal, proteinG: draft.proteinG, carbsG: draft.carbsG, fatG: draft.fatG,
            bmr: 0, tdee: 0, flooredAt1200: false)
        do {
            try repo.save(targets, source: .manual, from: .now,
                          belowFloorConfirmed: belowFloorConfirmed, waterMl: draft.waterMl)
            feedback = InlineFeedback(message: String(localized: "Obiettivi salvati."), kind: .info)
            load()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    private func restoreAutomatic() {
        focus = nil
        do {
            guard let profile = try repo.profile(), let weight = try repo.latestWeight() else { return }
            let input = TargetInput(
                sex: Sex(rawValue: profile.sexRaw) ?? .female, birthDate: profile.birthDate,
                heightCm: profile.heightCm, weightKg: weight.kg,
                activityLevel: ActivityLevel(rawValue: profile.activityLevelRaw) ?? .sedentary,
                goal: Goal(rawValue: profile.goalRaw) ?? .maintain, weeklyRateKg: profile.weeklyRateKg)
            try repo.save(TargetCalculator.compute(input, now: .now), source: .computed, from: .now,
                          waterMl: draft.waterMl)
            feedback = InlineFeedback(message: String(localized: "Calcolo automatico ripristinato."), kind: .info)
            load()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}

private struct TargetDraft: Equatable {
    var kcal: Int
    var proteinG: Int
    var carbsG: Int
    var fatG: Int
    var waterMl: Int

    init(kcal: Int, proteinG: Int, carbsG: Int, fatG: Int, waterMl: Int) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.waterMl = waterMl
    }

    init(_ target: TargetSet) {
        self.init(
            kcal: target.kcal, proteinG: target.proteinG, carbsG: target.carbsG,
            fatG: target.fatG, waterMl: target.waterMl)
    }
}

private struct TargetHeroView: View {
    let kcal: Binding<Int>
    let split: MacroSplit
    let sourceName: String
    var focus: FocusState<TargetsView.Field?>.Binding

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 88
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    textBlock
                    ring
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    textBlock
                    Spacer(minLength: 0)
                    ring
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Calorie")
                .font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(String(kcal.wrappedValue))
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                    .lineLimit(1)
                    .hidden()
                    .accessibilityHidden(true)
                    .padding(.trailing, 4)
                    .frame(minWidth: 44, alignment: .leading)
                    .overlay(alignment: .leading) {
                        WholeNumberField("Calorie, kcal", value: kcal)
                            .font(.largeTitle.bold())
                            .focused(focus, equals: .kcal)
                            .accessibilityIdentifier(TargetsView.Field.kcal.identifier)
                    }
                Text("kcal")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(sourceName)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = .kcal }
    }

    private var ring: some View {
        let size = min(ringSize, 120)
        return SegmentedGaugeRing(segments: split.segments, lineWidth: 12) {
            GaugeIcon(
                systemName: "flame.fill", foreground: Color(.systemBackground),
                background: .primary, size: size * 0.4)
        }
        .frame(width: size, height: size)
    }
}

private struct TargetAmountRow: View {
    let systemImage: String
    var tint: Color = .accentColor
    let title: String
    var detail: String?
    let value: Binding<Int>
    let unit: String
    let field: TargetsView.Field
    var focus: FocusState<TargetsView.Field?>.Binding

    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 72
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    titleBlock
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        amountField
                            .multilineTextAlignment(.leading)
                            .frame(minWidth: fieldWidth, alignment: .leading)
                        Text(unit)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    titleBlock
                    Spacer(minLength: 8)
                    amountField
                        .multilineTextAlignment(.trailing)
                        .frame(width: fieldWidth)
                    Text(unit)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = field }
    }

    private var titleBlock: some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(systemImage: systemImage, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var amountField: some View {
        WholeNumberField(LocalizedStringKey("\(title), \(unit)"), value: value)
            .font(.title3.weight(.semibold))
            .focused(focus, equals: field)
            .accessibilityIdentifier(field.identifier)
    }
}
