import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

extension NutrientDraft {
    /// Draft from an Open Food Facts product. Missing required values stay empty and are highlighted.
    init(remote product: RemoteProduct) {
        self.init()
        let n = product.nutrients
        let missing = product.missingFields
        name = product.name
        brand = product.brand ?? ""
        barcode = product.barcode
        basis = product.basis
        kcal = missing.contains(.kcal) ? nil : n.kcal
        kj = n.kj
        fat = missing.contains(.fat) ? nil : n.fat
        saturatedFat = n.saturatedFat
        carbs = missing.contains(.carbs) ? nil : n.carbs
        sugars = n.sugars
        fiber = n.fiber
        protein = missing.contains(.protein) ? nil : n.protein
        salt = n.salt
        servingGrams = product.servingGrams
        highlighted = missing
    }
}

/// Product read from Open Food Facts: completes missing fields, saves it as a Food and logs it (T047).
struct RemoteProductView: View {
    let product: RemoteProduct
    let day: Date
    let slot: MealSlot
    let origin: EntryOrigin
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var draft: NutrientDraft
    @State private var errors: [String] = []
    /// Personal food already stored with this barcode, if any (personal version wins by default).
    @State private var existing: Food?
    @State private var logTarget: Food?

    init(product: RemoteProduct, day: Date, slot: MealSlot, origin: EntryOrigin, onDone: @escaping () -> Void) {
        self.product = product
        self.day = day
        self.slot = slot
        self.origin = origin
        self.onDone = onDone
        _draft = State(initialValue: NutrientDraft(remote: product))
    }

    var body: some View {
        Form {
            Section("Prodotto") {
                TextField("Nome", text: $draft.name)
                TextField("Marca", text: $draft.brand)
                LabeledContent("Codice a barre", value: product.barcode)
                if let quantity = product.quantity {
                    LabeledContent("Confezione", value: quantity)
                }
                if let servingSize = product.servingSize {
                    LabeledContent("Porzione", value: servingSize)
                }
            }
            if !draft.highlighted.isEmpty {
                Section {
                    Label("Alcuni valori mancano su Open Food Facts: completali o leggi l'etichetta.",
                          systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
            }
            NutrientFields(draft: $draft)
            if let existing, existingDiffers(existing) {
                comparisonSection(existing: existing)
            }
            Section {
                Text("Dati prodotto: Open Food Facts, ODbL")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(errors, id: \.self) { Text($0).foregroundStyle(.red) }
        }
        .navigationTitle("Prodotto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Registra", action: register)
            }
        }
        .onAppear(perform: loadExisting)
        .onChange(of: draft) { clearFilledHighlights() }
        .navigationDestination(item: $logTarget) { food in
            LogFoodView(food: food, day: day, slot: slot, origin: origin, onDone: onDone)
        }
    }

    // MARK: - Comparison with a personal version

    private func existingDiffers(_ food: Food) -> Bool {
        draft.nutrients != food.nutrients || draft.basis != food.basis
    }

    private func comparisonSection(existing food: Food) -> some View {
        Section {
            ComparisonGrid(personal: food.nutrients, remote: draft.nutrients)
            Button("Tieni la mia versione") { logTarget = food }
            Button("Usa i dati di Open Food Facts") { replace(food) }
                .disabled(draft.nutrients == nil)
        } header: {
            Text("Hai già questo prodotto")
        } footer: {
            Text("Nella tua libreria c'è già un alimento con questo codice a barre, con valori diversi. Scegli quale tenere.")
        }
    }

    // MARK: - Actions

    private func loadExisting() {
        guard !product.barcode.isEmpty else { return }
        existing = try? FoodRepository(context: context).food(barcode: product.barcode)
    }

    private func clearFilledHighlights() {
        draft.highlighted = draft.highlighted.filter { key in
            switch key {
            case .kcal: draft.kcal == nil
            case .fat: draft.fat == nil
            case .carbs: draft.carbs == nil
            case .protein: draft.protein == nil
            default: true
            }
        }
    }

    private func register() {
        if let existing {
            guard !existingDiffers(existing) else {
                logTarget = existing
                return
            }
            errors = [String(localized: "Scegli quale versione tenere prima di registrare.")]
            return
        }
        errors = draft.blockingErrors()
        guard errors.isEmpty else { return }
        do {
            let food = try FoodSaver(context: context).saveNew(draft: draft, source: .openFoodFacts)
            food.offLastFetched = .now
            try context.save()
            logTarget = food
        } catch {
            errors = [error.localizedDescription]
        }
    }

    /// Replaces the personal values with the ones from Open Food Facts (chosen by the user).
    private func replace(_ food: Food) {
        errors = draft.blockingErrors()
        guard errors.isEmpty, let nutrients = draft.nutrients else { return }
        food.name = draft.name.trimmingCharacters(in: .whitespaces)
        food.brand = draft.brand.isEmpty ? nil : draft.brand
        food.basis = draft.basis
        food.nutrients = nutrients
        food.servings = draft.servings
        food.sourceRaw = FoodSource.openFoodFacts.rawValue
        food.offLastFetched = .now
        food.consistencyWarning = draft.consistencyWarning
        food.updatedAt = .now
        do {
            try context.save()
            logTarget = food
        } catch {
            errors = [error.localizedDescription]
        }
    }
}

/// Two-column comparison of the personal food and the Open Food Facts values, per 100 g/ml.
private struct ComparisonGrid: View {
    let personal: Nutrients
    let remote: Nutrients?

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            GridRow {
                Text("")
                Text("Tua").bold()
                Text("Open Food Facts").bold()
            }
            row("Energia (kcal)", personal.kcal, remote?.kcal)
            row("Grassi (g)", personal.fat, remote?.fat)
            row("Carboidrati (g)", personal.carbs, remote?.carbs)
            row("Proteine (g)", personal.protein, remote?.protein)
            row("Sale (g)", personal.salt, remote?.salt)
        }
        .font(.callout)
        .accessibilityElement(children: .contain)
    }

    private func row(_ title: LocalizedStringKey, _ mine: Double?, _ theirs: Double?) -> some View {
        GridRow {
            Text(title)
            Text(format(mine))
            Text(format(theirs))
        }
    }

    private func format(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "–"
    }
}
