import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

/// The single logging screen (spec 002 FR-025, FR-026, FR-009a). It serves library foods, Open Food Facts
/// and YAZIO products, and recipes. It replaces `LogFoodView`, `RemoteProductView` and `RecipeLogView`
/// in the search and recipe flows.
struct LogFoodScreen: View {
    enum Subject {
        case food(Food)
        case remote(RemoteProduct)
        case recipe(Recipe)
    }

    let subject: Subject
    let day: Date
    let origin: EntryOrigin
    var onLogged: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appDependencies) private var deps
    @State private var draft: NutrientDraft
    /// The source's current product when it differs from the saved food (FR-009a). Nil when there is nothing new.
    @State private var newerValues: RemoteProduct?
    @State private var mealSlot: MealSlot
    @State private var quantity: Double
    @State private var unit: QuantityUnit
    @State private var servingLabel: String?
    @State private var feedback: InlineFeedback?

    /// The required values, in the order they are shown.
    private static let requiredKeys: [NutrientKey] = [.kcal, .fat, .carbs, .protein]

    init(subject: Subject, day: Date, slot: MealSlot, origin: EntryOrigin, onLogged: @escaping () -> Void) {
        self.subject = subject
        self.day = day
        self.origin = origin
        self.onLogged = onLogged
        _mealSlot = State(initialValue: slot)

        // Default quantity: first serving × 1 when there are servings, otherwise 100 g or 100 ml.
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
            // Recipes default to one serving.
            unit = .serving
            quantity = 1
        }
        _draft = State(initialValue: draft)
        _quantity = State(initialValue: quantity)
        _unit = State(initialValue: unit)
        _servingLabel = State(initialValue: servingLabel)
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    if let brand, !brand.isEmpty {
                        Text(brand).foregroundStyle(.secondary)
                    }
                    Text(sourceLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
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
                              servings: servings, basis: basis, isRecipe: isRecipe)
                Picker("Pasto", selection: $mealSlot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
            }

            if let preview {
                Section("Valori") {
                    NutrientSummary(nutrients: preview)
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
        .task { await checkForNewerValues() }
        .navigationTitle("Registra")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Registra", action: register)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canLog)
            }
        }
        .onChange(of: unit) { _, newUnit in
            // Recipes switch between servings (1) and grams (one serving's weight), as before the single logging screen.
            guard case .recipe(let recipe) = subject else { return }
            quantity = newUnit == .serving ? 1 : Self.gramsPerServing(of: recipe)
        }
        .inlineFeedback($feedback)
    }

    // MARK: - Header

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

    // MARK: - Quantity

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

    /// Named servings. Online products use their own servings, or the one from the grams (`draft.servings`).
    private var servings: [Serving] {
        switch subject {
        case .food(let food): food.servings
        case .remote(let product): product.servings.isEmpty ? draft.servings : product.servings
        case .recipe: []
        }
    }

    private static func gramsPerServing(of recipe: Recipe) -> Double {
        let total = recipe.cookedWeightG ?? recipe.ingredients.reduce(0) { $0 + $1.grams }
        return total / Double(max(recipe.servings, 1))
    }

    // MARK: - Summary

    /// Absolute nutrients for the chosen quantity, read-only (FR-026).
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

    // MARK: - Missing values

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

    /// Online products need every required value before they can be saved.
    private var canLog: Bool {
        guard quantity > 0 else { return false }
        if case .remote = subject { return draft.nutrients != nil }
        return true
    }

    // MARK: - Actions

    private func register() {
        do {
            switch subject {
            case .food(let food):
                try logFood(food)
            case .remote(let product):
                guard let nutrients = draft.nutrients else { return }
                // Values edited on this screen are what gets saved and logged.
                let filled = RemoteProduct(
                    barcode: product.barcode, name: product.name, brand: product.brand,
                    quantity: product.quantity, servingSize: product.servingSize,
                    servingGrams: draft.servingGrams ?? product.servingGrams, basis: draft.basis,
                    nutrients: nutrients, missingFields: [], source: product.source,
                    secondarySource: product.secondarySource, sourceProductId: product.sourceProductId,
                    servings: product.servings, conflicts: product.conflicts, categoryKey: product.categoryKey)
                // An existing library food with this product is returned as it is (FR-009a).
                let food = try OnlineFoodSaver(context: context).saveOnline(filled, eans: product.eans)
                try logFood(food)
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

    // MARK: - Newer source values (FR-009a)

    /// Looks up the saved food's online source when online. Errors are ignored: the section just stays hidden.
    /// Only complete products are offered, because `updateFromSource` refuses incomplete ones.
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

    private func logFood(_ food: Food) throws {
        try DiaryRepository(context: context).log(
            food: food, quantity: quantity, unit: unit, servingLabel: servingLabel,
            slot: mealSlot, day: day, origin: origin)
    }
}
