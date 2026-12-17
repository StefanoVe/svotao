import NutritionCore
import SwiftData
import SwiftUI

/// Editable nutrition values of a food, shared by manual entry (T018) and label review (T028).
struct NutrientDraft: Equatable {
    var name = ""
    var brand = ""
    var barcode = ""
    var basis: Basis = .per100g
    var kcal: Double?
    var kj: Double?
    var fat: Double?
    var saturatedFat: Double?
    var carbs: Double?
    var sugars: Double?
    var fiber: Double?
    var protein: Double?
    var salt: Double?
    var servingGrams: Double?
    var highlighted: Set<NutrientKey> = []   // unread or inconsistent fields (FR-008)

    /// kcal, deriving it from kJ when missing.
    var effectiveKcal: Double? { kcal ?? kj.map(Nutrients.kcal(fromKJ:)) }

    var nutrients: Nutrients? {
        guard let kcal = effectiveKcal, let fat, let carbs, let protein else { return nil }
        return Nutrients(kcal: kcal, kj: kj, fat: fat, saturatedFat: saturatedFat, carbs: carbs,
                         sugars: sugars, fiber: fiber, protein: protein, salt: salt)
    }

    var servings: [Serving] {
        guard let g = servingGrams, g > 0 else { return [] }
        return [Serving(label: String(localized: "porzione"), grams: g)]
    }

    var trimmedBarcode: String? {
        let b = barcode.filter(\.isNumber)
        return b.isEmpty ? nil : b
    }

    /// Form-level validation (data-model.md `Food.name` non-empty, `Food.barcode` 8–14 digits,
    /// `Food.nutrients` rules). Returns blocking errors; the consistency warning is separate.
    func blockingErrors() -> [String] {
        let errors = fieldErrors()
        return [errors.name, errors.barcode, errors.nutrients].compactMap { $0 }
    }

    /// The same blocking errors, grouped by the field they belong to, so each one can be shown
    /// under its field (audit A-12).
    func fieldErrors() -> DraftFieldErrors {
        var errors = DraftFieldErrors()
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            errors.name = String(localized: "Il nome è obbligatorio.")
        }
        if let b = trimmedBarcode, !(8...14).contains(b.count) {
            errors.barcode = String(localized: "Il codice a barre deve avere da 8 a 14 cifre.")
        }
        guard let n = nutrients else {
            errors.nutrients = String(localized: "Servono almeno energia, grassi, carboidrati e proteine.")
            return errors
        }
        let result = NutrientValidation.validate(n, basis: basis)
        if !result.errors.isEmpty {
            errors.nutrients = String(localized: "Alcuni valori non sono plausibili.")
        }
        return errors
    }

    var consistencyWarning: Bool {
        guard let n = nutrients else { return false }
        return NutrientValidation.validate(n, basis: basis).consistencyWarning
            || NutrientValidation.energyMismatch(kcal: kcal, kj: kj)
    }
}

/// Blocking errors grouped by field. Each message is shown under the field it belongs to.
struct DraftFieldErrors: Equatable {
    var name: String?
    var barcode: String?
    /// Missing or implausible nutrient values (shown under the nutrient section).
    var nutrients: String?
}

/// The nutrient fields, with highlighted ones marked (used by manual entry and label review).
struct NutrientFields: View {
    @Binding var draft: NutrientDraft
    var errors = DraftFieldErrors()

    var body: some View {
        Section {
            Picker("Valori per", selection: $draft.basis) {
                Text("100 g").tag(Basis.per100g)
                Text("100 ml").tag(Basis.per100ml)
            }
            .pickerStyle(.segmented)
            row("Energia (kcal)", \.kcal, .kcal)
            row("Energia (kJ)", \.kj, .kj)
            row("Grassi (g)", \.fat, .fat)
            row("di cui saturi (g)", \.saturatedFat, .saturatedFat)
            row("Carboidrati (g)", \.carbs, .carbs)
            row("di cui zuccheri (g)", \.sugars, .sugars)
            row("Fibre (g)", \.fiber, .fiber)
            row("Proteine (g)", \.protein, .protein)
            row("Sale (g)", \.salt, .salt)
        } header: {
            Text("Valori nutrizionali")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                FieldError(errors.nutrients)
                if draft.consistencyWarning {
                    Label {
                        Text("L'energia non torna con i macronutrienti (oltre il 15%). Controlla i valori.")
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Color("Warning"))
                    }
                }
            }
        }
        Section("Porzione") {
            TextField(draft.basis == .per100ml ? "ml per porzione" : "g per porzione",
                      value: $draft.servingGrams, format: .number)
                .keyboardType(.decimalPad)
        }
    }

    private func row(_ title: LocalizedStringKey, _ kp: WritableKeyPath<NutrientDraft, Double?>, _ key: NutrientKey) -> some View {
        LabeledContent {
            TextField("–", value: $draft[dynamicMember: kp], format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        } label: {
            HStack {
                Text(title)
                if draft.highlighted.contains(key) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Color("Warning"))
                        .accessibilityLabel("Da controllare")
                }
            }
        }
    }
}

private extension Binding where Value == NutrientDraft {
    subscript(dynamicMember kp: WritableKeyPath<NutrientDraft, Double?>) -> Binding<Double?> {
        Binding<Double?>(get: { wrappedValue[keyPath: kp] }, set: { wrappedValue[keyPath: kp] = $0 })
    }
}

/// Manual food creation/editing, optionally logging it (T018, FR-014).
struct FoodFormView: View {
    enum Mode {
        case createAndLog(day: Date, slot: MealSlot)
        case edit(Food)
    }

    let mode: Mode
    var onDone: () -> Void
    /// Barcode pre-filled for a new food (the code from a scan that found nothing).
    var barcode: String? = nil
    @Environment(\.modelContext) private var context
    @State private var draft = NutrientDraft()
    @State private var quantity: Double = 100
    @State private var fieldErrors = DraftFieldErrors()
    @State private var feedback: InlineFeedback?

    var body: some View {
        Form {
            Section("Alimento") {
                TextField("Nome", text: $draft.name)
                FieldError(fieldErrors.name)
                TextField("Marca (facoltativa)", text: $draft.brand)
                TextField("Codice a barre (facoltativo)", text: $draft.barcode).keyboardType(.numberPad)
                FieldError(fieldErrors.barcode)
            }
            NutrientFields(draft: $draft, errors: fieldErrors)
            if case .createAndLog = mode {
                Section("Quantità mangiata") {
                    TextField("Quantità", value: $quantity, format: .number).keyboardType(.decimalPad)
                }
            }
        }
        .inlineFeedback($feedback)
        .navigationTitle("Alimento")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Salva", action: save) }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard case .edit(let food) = mode else {
            if let barcode, draft.barcode.isEmpty { draft.barcode = barcode }
            return
        }
        let n = food.nutrients
        draft = NutrientDraft(
            name: food.name, brand: food.brand ?? "", barcode: food.barcode ?? "", basis: food.basis,
            kcal: n.kcal, kj: n.kj, fat: n.fat, saturatedFat: n.saturatedFat, carbs: n.carbs,
            sugars: n.sugars, fiber: n.fiber, protein: n.protein, salt: n.salt,
            servingGrams: food.servings.first?.grams)
    }

    private func save() {
        fieldErrors = draft.fieldErrors()
        guard fieldErrors == DraftFieldErrors(), let nutrients = draft.nutrients else { return }
        do {
            switch mode {
            case .edit(let food):
                food.name = draft.name.trimmingCharacters(in: .whitespaces)
                food.brand = draft.brand.isEmpty ? nil : draft.brand
                food.barcode = draft.trimmedBarcode
                food.basis = draft.basis
                food.nutrients = nutrients
                food.servings = draft.servings
                food.consistencyWarning = draft.consistencyWarning
                food.updatedAt = .now
                try context.save()
            case .createAndLog(let day, let slot):
                let food = try FoodSaver(context: context).saveNew(draft: draft, source: .manual)
                try DiaryRepository(context: context).log(
                    food: food, quantity: quantity, unit: draft.basis == .per100ml ? .ml : .g,
                    slot: slot, day: day, origin: .manual)
            }
            onDone()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}

/// Creates a Food from a draft; if the barcode already exists in the library the personal
/// version is kept and returned (spec edge case: personal version wins).
@MainActor
struct FoodSaver {
    let context: ModelContext

    func saveNew(draft: NutrientDraft, source: FoodSource) throws -> Food {
        guard let nutrients = draft.nutrients else { throw RepositoryError.invalidQuantity }
        if let code = draft.trimmedBarcode, let existing = try FoodRepository(context: context).food(barcode: code) {
            return existing
        }
        let food = Food(
            name: draft.name.trimmingCharacters(in: .whitespaces),
            brand: draft.brand.isEmpty ? nil : draft.brand, barcode: draft.trimmedBarcode,
            basis: draft.basis, nutrients: nutrients, servings: draft.servings, source: source,
            consistencyWarning: draft.consistencyWarning)
        context.insert(food)
        try context.save()
        return food
    }
}
