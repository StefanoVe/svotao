import NutritionCore
import SwiftData
import SwiftUI

/// Creates or edits a recurring meal: name, slot, weekdays and items from the food library (T058).
struct RecurringMealEditor: View {
    let meal: RecurringMeal?
    var onDone: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var slot: MealSlot
    @State private var weekdays: Int
    @State private var items: [RecurringItem]
    @State private var addingItem = false
    @State private var feedback: InlineFeedback?

    init(meal: RecurringMeal?, onDone: @escaping () -> Void = {}) {
        self.meal = meal
        self.onDone = onDone
        _name = State(initialValue: meal?.name ?? "")
        _slot = State(initialValue: meal?.mealSlot ?? .breakfast)
        _weekdays = State(initialValue: meal?.weekdays ?? 0)
        _items = State(initialValue: meal?.items ?? [])
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && weekdays != 0 && !items.isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField("Nome", text: $name)
                Picker("Pasto", selection: $slot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
            }
            Section("Giorni") {
                ForEach(0..<7, id: \.self) { bit in
                    Toggle(RecurringWeekdays.names[bit], isOn: Binding(
                        get: { weekdays & (1 << bit) != 0 },
                        set: { on in
                            if on { weekdays |= 1 << bit } else { weekdays &= ~(1 << bit) }
                        }))
                }
            }
            Section {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack {
                        Text(RecurringLogging.name(for: item, in: context) ?? "Alimento mancante")
                        Spacer()
                        Text(describe(item)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { items.remove(atOffsets: $0) }
                SvotaoButton(.add) { addingItem = true }
                    .accessibilityLabel("Aggiungi alimento")
            } header: {
                Text("Alimenti")
            } footer: {
                Text("Non si registra da solo: compare come «Da confermare».")
            }
        }
        .inlineFeedback($feedback)
        .navigationTitle(meal == nil ? "Nuovo pasto ricorrente" : "Modifica pasto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Salva") { save() }.disabled(!isValid)
            }
        }
        .sheet(isPresented: $addingItem) {
            NavigationStack {
                RecurringItemPicker { items.append($0) }
            }
        }
    }

    private func describe(_ item: RecurringItem) -> String {
        let q = item.quantity.formatted(.number.precision(.fractionLength(0...1)))
        switch item.unit {
        case .g: return "\(q) g"
        case .ml: return "\(q) ml"
        case .serving: return "\(q) × \(item.servingLabel ?? "porzione")"
        }
    }

    private func save() {
        guard isValid else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let meal {
            meal.name = trimmed
            meal.mealSlotRaw = slot.rawValue
            meal.weekdays = weekdays
            meal.items = items
            meal.updatedAt = .now
        } else {
            context.insert(RecurringMeal(name: trimmed, mealSlot: slot, weekdays: weekdays, items: items))
        }
        do {
            try context.save()
            onDone()
            dismiss()
        } catch {
            feedback = InlineFeedback(message: "Salvataggio non riuscito: \(error.localizedDescription)")
        }
    }
}

/// Picks one food from the library and its quantity and unit (T058).
struct RecurringItemPicker: View {
    var onPick: (RecurringItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Food> { !$0.isArchived }, sort: \Food.name) private var foods: [Food]
    @State private var search = ""
    @State private var selected: Food?
    @State private var quantity: Double = 100
    @State private var unit: QuantityUnit = .g
    @State private var servingLabel: String?

    private var matches: [Food] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? foods : foods.filter { $0.name.localizedStandardContains(q) }
    }

    var body: some View {
        Group {
            if let food = selected {
                Form {
                    Section(food.name) {
                        QuantityField(quantity: $quantity, unit: $unit, servingLabel: $servingLabel,
                                      servings: food.servings, basis: food.basis)
                    }
                    Section {
                        Button("Cambia alimento") { selected = nil }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Aggiungi") {
                            onPick(RecurringItem(
                                foodId: food.id, recipeId: nil, quantity: quantity, unit: unit,
                                servingLabel: unit == .serving ? servingLabel : nil))
                            dismiss()
                        }
                        .disabled(quantity <= 0)
                    }
                }
            } else {
                List(matches) { food in
                    Button {
                        select(food)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(food.name)
                            if let brand = food.brand {
                                Text(brand).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .searchable(text: $search)
            }
        }
        .navigationTitle("Alimento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SvotaoButton(.close, role: .close) { dismiss() }
            }
        }
    }

    private func select(_ food: Food) {
        selected = food
        if let first = food.servings.first {
            unit = .serving
            servingLabel = first.label
            quantity = 1
        } else {
            unit = food.basis == .per100ml ? .ml : .g
            servingLabel = nil
            quantity = 100
        }
    }
}
