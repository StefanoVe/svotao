import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

struct LogFoodScreen: View {
    enum Subject {
        case food(Food)
        case remote(RemoteProduct)
        case recipe(Recipe)
    }

    let subject: Subject
    let day: Date
    let origin: EntryOrigin
    let replacing: DiaryEntry?
    var onLogged: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appDependencies) private var deps
    @State private var draft: NutrientDraft
    @State private var newerValues: RemoteProduct?
    @State private var mealSlot: MealSlot
    @State private var quantity: Double
    @State private var unit: QuantityUnit
    @State private var servingLabel: String?
    @State private var feedback: InlineFeedback?

    private static let requiredKeys: [NutrientKey] = [.kcal, .fat, .carbs, .protein]

    init(
        subject: Subject,
        day: Date,
        slot: MealSlot,
        origin: EntryOrigin,
        replacing: DiaryEntry? = nil,
        onLogged: @escaping () -> Void
    ) {
        self.subject = subject
        self.day = day
        self.origin = origin
        self.replacing = replacing
        self.onLogged = onLogged
        _mealSlot = State(initialValue: slot)

        var draft = NutrientDraft()
        var quantity: Double = 100
        var unit: QuantityUnit = .g
        var servingLabel: String?
        switch subject {
        case .food(let food):
            if let first = food.servings.first {
                unit = .serving
                servingLabel = first.label
                quantity = 1
            } else {
                unit = food.basis == .per100ml ? .ml : .g
            }
        case .remote(let product):
            draft = NutrientDraft(remote: product)
            let servings = product.servings.isEmpty ? draft.servings : product.servings
            if let first = servings.first {
                unit = .serving
                servingLabel = first.label
                quantity = 1
            } else {
                unit = product.basis == .per100ml ? .ml : .g
            }
        case .recipe:
            unit = .serving
            quantity = 1
        }
        if let replacing, Self.keepsAmount(of: replacing, servings: Self.servings(of: subject, draft: draft)) {
            quantity = replacing.quantity
            unit = replacing.unit
            servingLabel = replacing.servingLabel
        }
        _draft = State(initialValue: draft)
        _quantity = State(initialValue: quantity)
        _unit = State(initialValue: unit)
        _servingLabel = State(initialValue: servingLabel)
    }

    var body: some View {
        List {
            Section {
                header
            }

            if case .remote(let product) = subject, !product.conflicts.isEmpty {
                Section {
                    Label {
                        Text("Le fonti danno valori diversi: usati quelli di Open Food Facts")
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Color("Warning"))
                    }
                }
            }

            if !missingKeys.isEmpty {
                Section {
                    ForEach(missingKeys, id: \.self) { key in
                        LabeledContent(Self.title(for: key)) {
                            TextField("–", value: binding(for: key), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                        FieldError(binding(for: key).wrappedValue == nil ? "Valore mancante" : nil)
                    }
                } header: {
                    Text("Valori mancanti")
                } footer: {
                    Text("Open Food Facts non ha questi valori. Completali o leggi l'etichetta.")
                }
            }

            Section {
                QuantityField(quantity: $quantity, unit: $unit, servingLabel: $servingLabel,
                              servings: servings, basis: basis, isRecipe: isRecipe,
                              numberFont: .title3.weight(.semibold))
            } header: {
                Text("Quantità")
            }

            if replacing == nil {
                Section {
                    Picker("Pasto", selection: $mealSlot) {
                        ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                    }
                }
            }

            if let preview {
                Section("Valori") {
                    LogValuesView(nutrients: preview)
                }
            }

            if case .remote = subject {
                Section {
                    NavigationLink {
                        Form {
                            NutrientFields(draft: $draft)
                        }
                        .navigationTitle("Valori nutrizionali")
                        .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("Modifica valori", systemImage: "slider.horizontal.3")
                    }
                }
            }

            if case .remote(let product) = subject {
                Section {
                    Text(product.source == .yazio ? "Dati: YAZIO" : "Dati: Open Food Facts (ODbL)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if case .food(let food) = subject, let fresh = newerValues {
                Section {
                    Text("Valori più recenti disponibili: \(Int(fresh.nutrients.kcal.rounded())) kcal/100\(fresh.basis == .per100ml ? "ml" : "g")")
                    Button("Aggiorna valori") { updateValues(food, from: fresh) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background { DiaryHeaderBackground() }
        .safeAreaInset(edge: .bottom) {
            Button(action: register) {
                Label("Registra", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(!canLog)
            .accessibilityIdentifier("logFood.register")
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .task { await checkForNewerValues() }
        .navigationTitle("Registra")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: unit) { _, newUnit in
            guard case .recipe(let recipe) = subject else { return }
            quantity = newUnit == .serving ? 1 : Self.gramsPerServing(of: recipe)
        }
        .inlineFeedback($feedback)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            FoodCategoryIconView(name: categoryIconName)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                if let brand, !brand.isEmpty {
                    Text(brand)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(sourceLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if isAIEstimate {
                    EstimateBadge()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var isAIEstimate: Bool {
        if case .food(let food) = subject { return food.source == .aiEstimate }
        return false
    }

    private var categoryIconName: String {
        switch subject {
        case .food(let food): food.categoryKey ?? FoodCategoryIcon.fallback
        case .remote(let product): product.categoryKey ?? FoodCategoryIcon.fallback
        case .recipe: FoodCategoryIcon.fallback
        }
    }

    private var title: String {
        switch subject {
        case .food(let food): food.name
        case .remote(let product): product.name
        case .recipe(let recipe): recipe.name
        }
    }

    private var brand: String? {
        switch subject {
        case .food(let food): food.brand
        case .remote(let product): product.brand
        case .recipe: nil
        }
    }

    private var sourceLine: String {
        switch subject {
        case .food: "Salvato"
        case .remote(let product): product.source == .yazio ? "YAZIO · fonte non ufficiale" : "Open Food Facts"
        case .recipe: "Ricetta"
        }
    }

    private var isRecipe: Bool {
        if case .recipe = subject { return true }
        return false
    }

    private var basis: Basis {
        switch subject {
        case .food(let food): food.basis
        case .remote: draft.basis
        case .recipe: .per100g
        }
    }

    private var servings: [Serving] {
        switch subject {
        case .food(let food): food.servings
        case .remote(let product): product.servings.isEmpty ? draft.servings : product.servings
        case .recipe: []
        }
    }

    private static func servings(of subject: Subject, draft: NutrientDraft) -> [Serving] {
        switch subject {
        case .food(let food): food.servings
        case .remote(let product): product.servings.isEmpty ? draft.servings : product.servings
        case .recipe: []
        }
    }

    private static func keepsAmount(of entry: DiaryEntry, servings: [Serving]) -> Bool {
        guard entry.unit == .serving else { return true }
        return servings.contains { $0.label == entry.servingLabel }
    }

    private static func gramsPerServing(of recipe: Recipe) -> Double {
        let total = recipe.cookedWeightG ?? recipe.ingredients.reduce(0) { $0 + $1.grams }
        return total / Double(max(recipe.servings, 1))
    }

    private var preview: Nutrients? {
        switch subject {
        case .food(let food):
            DiaryRepository.snapshot(food: food, recipe: nil, quantity: quantity, unit: unit, servingLabel: servingLabel)
        case .recipe(let recipe):
            DiaryRepository.snapshot(food: nil, recipe: recipe, quantity: quantity, unit: unit, servingLabel: nil)
        case .remote:
            draft.nutrients.flatMap { per in
                QuantityConverter.amount(quantity: quantity, unit: unit, servingLabel: servingLabel, servings: servings)
                    .map { per.forAmount($0) }
            }
        }
    }

    private var missingKeys: [NutrientKey] {
        guard case .remote(let product) = subject else { return [] }
        return Self.requiredKeys.filter { product.missingFields.contains($0) }
    }

    private static func title(for key: NutrientKey) -> String {
        switch key {
        case .kcal: "Energia (kcal)"
        case .fat: "Grassi (g)"
        case .carbs: "Carboidrati (g)"
        case .protein: "Proteine (g)"
        default: key.rawValue
        }
    }

    private func binding(for key: NutrientKey) -> Binding<Double?> {
        switch key {
        case .kcal: $draft.kcal
        case .fat: $draft.fat
        case .carbs: $draft.carbs
        case .protein: $draft.protein
        default: .constant(nil)
        }
    }

    private var canLog: Bool {
        guard quantity > 0 else { return false }
        if case .remote = subject { return draft.nutrients != nil }
        return true
    }

    private func register() {
        do {
            switch subject {
            case .food(let food):
                try commit(food)
            case .remote(let product):
                guard let nutrients = draft.nutrients else { return }
                let filled = RemoteProduct(
                    barcode: product.barcode, name: product.name, brand: product.brand,
                    quantity: product.quantity, servingSize: product.servingSize,
                    servingGrams: draft.servingGrams ?? product.servingGrams, basis: draft.basis,
                    nutrients: nutrients, missingFields: [], source: product.source,
                    secondarySource: product.secondarySource, sourceProductId: product.sourceProductId,
                    servings: product.servings, conflicts: product.conflicts, categoryKey: product.categoryKey)
                let food = try OnlineFoodSaver(context: context).saveOnline(filled, eans: product.eans)
                try commit(food)
            case .recipe(let recipe):
                try DiaryRepository(context: context).log(
                    recipe: recipe, quantity: quantity, unit: unit, slot: mealSlot, day: day, origin: .manual)
            }
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
            return
        }
        onLogged()
        if isRecipe { dismiss() }
    }

    private func checkForNewerValues() async {
        guard case .food(let food) = subject, deps.connectivity.isOnline,
              let productId = food.sourceProductId else { return }
        let fresh: RemoteProduct?
        switch food.source {
        case .openFoodFacts:
            fresh = try? await deps.foodLookup.product(barcode: productId)
        case .yazio:
            fresh = try? await deps.yazio.product(id: productId)
        default:
            return
        }
        guard let fresh, fresh.missingFields.isEmpty,
              OnlineFoodSaver(context: context).hasNewerValues(food, comparedTo: fresh) else { return }
        newerValues = fresh
    }

    private func updateValues(_ food: Food, from product: RemoteProduct) {
        do {
            try OnlineFoodSaver(context: context).updateFromSource(food, with: product)
            newerValues = nil
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    private func commit(_ food: Food) throws {
        if let replacing {
            try replaceEntry(replacing, with: food)
        } else {
            try logFood(food)
        }
    }

    private func logFood(_ food: Food) throws {
        try DiaryRepository(context: context).log(
            food: food, quantity: quantity, unit: unit, servingLabel: servingLabel,
            slot: mealSlot, day: day, origin: origin)
    }

    private func replaceEntry(_ entry: DiaryEntry, with food: Food) throws {
        let repository = DiaryRepository(context: context)
        if quantity != entry.quantity || unit != entry.unit || servingLabel != entry.servingLabel {
            try repository.update(
                entry, quantity: quantity, unit: unit, servingLabel: servingLabel,
                slot: entry.mealSlot, day: entry.day)
        }
        try repository.replaceFood(entry, with: food)
    }
}

private struct LogValuesView: View {
    let nutrients: Nutrients

    @ScaledMetric(relativeTo: .body) private var heroRingSize: CGFloat = 88
    @ScaledMetric(relativeTo: .body) private var tileRingSize: CGFloat = 60
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var kcal: Int { Int(nutrients.kcal.rounded()) }

    private var shares: (protein: Double, carbs: Double, fat: Double) {
        let protein = nutrients.protein * 4
        let carbs = nutrients.carbs * 4
        let fat = nutrients.fat * 9
        let total = protein + carbs + fat
        guard total > 0 else { return (0, 0, 0) }
        return (protein / total, carbs / total, fat / total)
    }

    var body: some View {
        let shares = shares
        VStack(alignment: .leading, spacing: 12) {
            hero
            let protein = LogMacroTile(
                grams: nutrients.protein, name: String(localized: "diary.nutrient.protein", defaultValue: "Proteine"),
                color: Color("RingProtein"), symbol: "dumbbell.fill", share: shares.protein, ringSize: tileRingSize)
            let carbs = LogMacroTile(
                grams: nutrients.carbs, name: String(localized: "diary.nutrient.carbs", defaultValue: "Carboidrati"),
                color: Color("RingCarbs"), symbol: "bolt.fill", share: shares.carbs, ringSize: tileRingSize)
            let fat = LogMacroTile(
                grams: nutrients.fat, name: String(localized: "diary.nutrient.fat", defaultValue: "Grassi"),
                color: Color("RingFat"), symbol: "oval.fill", share: shares.fat, ringSize: tileRingSize)

            if dynamicTypeSize >= .accessibility1 {
                VStack(spacing: 8) {
                    protein
                    carbs
                    fat
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    protein.frame(maxWidth: .infinity)
                    carbs.frame(maxWidth: .infinity)
                    fat.frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("logFood.values")
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(kcal, format: .number)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                Text("kcal")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            GaugeIcon(systemName: "flame.fill", foreground: Color(.systemBackground), background: .primary, size: min(heroRingSize, 120) * 0.6)
        }
    }

    private var accessibilityText: String {
        let protein = nutrients.protein.formatted(.number.precision(.fractionLength(0...1)))
        let carbs = nutrients.carbs.formatted(.number.precision(.fractionLength(0...1)))
        let fat = nutrients.fat.formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "Energia \(kcal) kcal, proteine \(protein) g, carboidrati \(carbs) g, grassi \(fat) g")
    }
}

private struct LogMacroTile: View {
    let grams: Double
    let name: String
    let color: Color
    let symbol: String
    let share: Double
    let ringSize: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            Text("\(grams.formatted(.number.precision(.fractionLength(0...1)))) g")
                .font(.title3.bold())
                .monospacedDigit()
            Text(name)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            GaugeRing(progress: share, color: color, lineWidth: 8) {
                GaugeIcon(systemName: symbol, foreground: color, background: Color(.tertiarySystemFill), size: ringSize * 0.38)
            }
            .frame(width: ringSize, height: ringSize)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
