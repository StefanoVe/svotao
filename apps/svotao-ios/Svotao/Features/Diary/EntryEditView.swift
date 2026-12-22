import NutritionCore
import SwiftData
import SwiftUI

struct EntryEditView: View {
    let entry: DiaryEntry
    var onReplaceFood: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var quantity: Double
    @State private var unit: QuantityUnit
    @State private var servingLabel: String?
    @State private var slot: MealSlot
    @State private var day: Date
    @State private var feedback: InlineFeedback?

    init(entry: DiaryEntry, onReplaceFood: (() -> Void)? = nil) {
        self.entry = entry
        self.onReplaceFood = onReplaceFood
        _quantity = State(initialValue: entry.quantity)
        _unit = State(initialValue: entry.unit)
        _servingLabel = State(initialValue: entry.servingLabel)
        _slot = State(initialValue: entry.mealSlot)
        _day = State(initialValue: entry.day)
    }

    var body: some View {
        NavigationStack {
            if entry.isDeleted || entry.modelContext == nil {
                Color.clear
            } else {
                editor
            }
        }
    }

    private var editor: some View {
        List {
            Section {
                header
            }

            Section {
                quantityRows
            } header: {
                Text("Quantità")
            }

            Section {
                Picker("Pasto", selection: $slot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
                DatePicker("Giorno", selection: $day, displayedComponents: .date)
            }

            if let preview {
                Section("Valori") {
                    LogValuesView(nutrients: preview)
                }
            }

            Section {
                if entry.food != nil {
                    NavigationLink {
                        EntryValuesEditView(entry: entry)
                    } label: {
                        EntryActionLabel(
                            title: SvotaoAction.editValues.title,
                            systemImage: SvotaoAction.editValues.systemImage ?? "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("entryEdit.editValues")

                    Button {
                        onReplaceFood?()
                    } label: {
                        EntryActionLabel(
                            title: "Sostituisci alimento",
                            systemImage: SvotaoAction.findAlternatives.systemImage ?? "rectangle.2.swap")
                    }
                    .accessibilityIdentifier("entryEdit.replaceFood")
                }

                Button(action: duplicate) {
                    EntryActionLabel(title: "Salva come copia", systemImage: "plus.square.on.square")
                }
                .disabled(!isQuantityValid)
                .accessibilityIdentifier("entryEdit.duplicate")
            }

            Section {
                Button(role: .destructive, action: delete) {
                    Label {
                        Text("Elimina voce")
                            .foregroundStyle(.red)
                    } icon: {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background { DiaryHeaderBackground() }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            saveButton
        }
        .navigationTitle("Modifica")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
        }
        .onChange(of: unit) { oldUnit, newUnit in
            quantity = convertedQuantity(from: oldUnit, to: newUnit)
        }
        .inlineFeedback($feedback)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            FoodCategoryIconView(name: entry.food?.categoryKey ?? FoodCategoryIcon.fallback)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.displayName)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                if let brand = entry.food?.brand, !brand.isEmpty {
                    Text(brand)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if entry.recipe != nil {
                    Text("Ricetta")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if entry.nutritionEstimated {
                    EstimateBadge()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var quantityRows: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    amountField
                    HStack(spacing: 12) {
                        unitPicker
                        stepper
                    }
                }
            } else {
                HStack(spacing: 12) {
                    amountField
                    unitPicker
                    stepper
                }
            }

            if unit == .serving, !servings.isEmpty {
                servingPicker
            }

            if !isQuantityValid {
                FieldError(String(localized: "Inserisci una quantità maggiore di zero"))
            }
        }
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField("Quantità", value: $quantity, format: .number)
                .keyboardType(.decimalPad)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            if let equivalence = equivalenceText {
                Text(equivalence)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unitPicker: some View {
        Picker("Unità", selection: $unit) {
            Text(basis == .per100ml ? "ml" : "g").tag(basis == .per100ml ? QuantityUnit.ml : .g)
            if !servings.isEmpty || entry.recipe != nil {
                Text("porzioni").tag(QuantityUnit.serving)
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var stepper: some View {
        Stepper("Quantità", value: $quantity, in: quantityRange, step: quantityStep)
            .labelsHidden()
            .fixedSize()
    }

    private var servingPicker: some View {
        Picker("Porzione", selection: Binding(
            get: { servingLabel ?? servings.first?.label ?? "" },
            set: { servingLabel = $0 })
        ) {
            ForEach(servings, id: \.label) { serving in
                Text("\(serving.label) (\(Int(serving.grams)) \(basis == .per100ml ? "ml" : "g"))")
                    .tag(serving.label)
            }
        }
    }

    private var servings: [Serving] { entry.food?.servings ?? [] }

    private var basis: Basis { entry.food?.basis ?? .per100g }

    private var saveButton: some View {
        Button(action: save) {
            Label("Salva", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!canSave)
        .accessibilityIdentifier("entryEdit.save")
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var repository: DiaryRepository { DiaryRepository(context: context) }

    private var preview: Nutrients? {
        repository.snapshot(for: entry, quantity: quantity, unit: unit, servingLabel: servingLabel)
    }

    private var isQuantityValid: Bool { quantity > 0 }

    private var canSave: Bool { isQuantityValid && preview != nil }

    private var quantityStep: Double { unit == .serving ? 0.5 : 10 }

    private var quantityRange: ClosedRange<Double> { unit == .serving ? 0.5...9999 : 1...9999 }

    private var gramsPerServing: Double? {
        if let recipe = entry.recipe {
            return recipeGramsPerServing(recipe)
        }
        return QuantityConverter.amount(
            quantity: 1, unit: .serving, servingLabel: servingLabel, servings: entry.food?.servings ?? [])
    }

    private var equivalentGrams: Double? {
        guard unit == .serving, let perServing = gramsPerServing, perServing > 0 else { return nil }
        return perServing * quantity
    }

    private var equivalenceText: String? {
        guard let grams = equivalentGrams else { return nil }
        let amount = grams.formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "= \(amount) g")
    }

    private func convertedQuantity(from oldUnit: QuantityUnit, to newUnit: QuantityUnit) -> Double {
        guard let perServing = gramsPerServing, perServing > 0 else { return quantity }
        switch (oldUnit, newUnit) {
        case (.serving, .g), (.serving, .ml):
            return roundedToHundredths(quantity * perServing)
        case (.g, .serving), (.ml, .serving):
            return roundedToHundredths(quantity / perServing)
        default:
            return quantity
        }
    }

    private func roundedToHundredths(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            dismiss()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    private func save() {
        perform {
            try repository.update(
                entry, quantity: quantity, unit: unit, servingLabel: servingLabel,
                slot: slot, day: day)
        }
    }

    private func duplicate() {
        perform {
            try repository.duplicate(
                entry, quantity: quantity, unit: unit, servingLabel: servingLabel,
                slot: slot, day: day)
        }
    }

    private func delete() {
        perform {
            try repository.delete(entry)
        }
    }
}

private struct EntryActionLabel: View {
    let title: LocalizedStringResource
    let systemImage: String
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Label {
            Text(title)
                .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(isEnabled ? Color.accentColor : Color.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private func recipeGramsPerServing(_ recipe: Recipe) -> Double {
    let total = recipe.cookedWeightG ?? recipe.ingredients.reduce(0) { $0 + $1.grams }
    return total / Double(max(recipe.servings, 1))
}

struct EntryValuesEditView: View {
    @Bindable var entry: DiaryEntry
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft = NutrientDraft()
    @State private var fieldErrors = DraftFieldErrors()
    @State private var feedback: InlineFeedback?
    @State private var isLoaded = false

    var body: some View {
        Form {
            NutrientFields(draft: $draft, errors: fieldErrors)
        }
        .scrollContentBackground(.hidden)
        .background { DiaryHeaderBackground() }
        .navigationTitle("Modifica valori")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Salva", action: save) }
        }
        .onAppear(perform: load)
        .inlineFeedback($feedback)
    }

    private func load() {
        guard !isLoaded, let food = entry.food else { return }
        isLoaded = true
        let n = per100Nutrients(of: food)
        draft = NutrientDraft(
            name: food.name, brand: food.brand ?? "", barcode: food.barcode ?? "", basis: food.basis,
            kcal: n.kcal, kj: n.kj, fat: n.fat, saturatedFat: n.saturatedFat, carbs: n.carbs,
            sugars: n.sugars, fiber: n.fiber, protein: n.protein, salt: n.salt,
            servingGrams: food.servings.first?.grams)
    }

    private func per100Nutrients(of food: Food) -> Nutrients {
        guard let grams = QuantityConverter.amount(
            quantity: entry.quantity, unit: entry.unit, servingLabel: entry.servingLabel,
            servings: food.servings), grams > 0
        else { return food.nutrients }
        return entry.nutrientsSnapshot.scaled(by: 100 / grams)
    }

    private func save() {
        fieldErrors = draft.fieldErrors()
        guard fieldErrors == DraftFieldErrors(), let per100 = draft.nutrients else { return }
        do {
            try DiaryRepository(context: context).replaceValues(entry, per100: per100)
            dismiss()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}
