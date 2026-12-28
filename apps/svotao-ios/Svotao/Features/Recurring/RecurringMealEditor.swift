import NutritionCore
import SwiftData
import SwiftUI

struct RecurringMealEditor: View {
    let meal: RecurringMeal?
    var onDone: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @ScaledMetric(relativeTo: .body) private var circleBase: CGFloat = 36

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

    private var circleSize: CGFloat {
        min(circleBase, 44)
    }

    private var selectedContent: Color {
        colorScheme == .dark && colorSchemeContrast == .increased ? Color.black : Color.white
    }

    var body: some View {
        Form {
            Section {
                TextField("Nome", text: $name)
                Picker("Pasto", selection: $slot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
            }
            Section {
                weekdaySelector
                if weekdays != 0 {
                    Text(RecurringWeekdays.summary(weekdays))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Giorni")
            }
            Section {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    itemRow(item)
                }
                .onDelete { items.remove(atOffsets: $0) }
                Button { addingItem = true } label: {
                    SettingsActionLabel("Aggiungi alimento", systemImage: "plus")
                }
            } header: {
                Text("Alimenti")
            } footer: {
                Text("Non si registra da solo: compare come «Da confermare».")
            }
        }
        .diaryScreenStyle()
        .safeAreaInset(edge: .bottom) {
            SettingsPrimaryButton("Salva", systemImage: "checkmark.circle.fill") { save() }
                .disabled(!isValid)
                .accessibilityIdentifier("recurring.save")
        }
        .inlineFeedback($feedback)
        .navigationTitle(meal == nil ? "Nuovo pasto ricorrente" : "Modifica pasto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
        }
        .sheet(isPresented: $addingItem) {
            NavigationStack {
                RecurringItemPicker { items.append($0) }
            }
        }
    }

    @ViewBuilder
    private var weekdaySelector: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ForEach(0..<7, id: \.self) { bit in
                Toggle(RecurringWeekdays.names[bit], isOn: Binding(
                    get: { dayIsOn(bit) },
                    set: { setDay(bit, on: $0) }))
            }
        } else {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { bit in
                    dayButton(bit)
                }
            }
        }
    }

    private func dayButton(_ bit: Int) -> some View {
        let isOn = dayIsOn(bit)
        return Button { setDay(bit, on: !isOn) } label: {
            Text(verbatim: String(RecurringWeekdays.names[bit].prefix(1)))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? selectedContent : Color.primary)
                .frame(width: circleSize, height: circleSize)
                .background(isOn ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(RecurringWeekdays.names[bit])
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func dayIsOn(_ bit: Int) -> Bool {
        weekdays & (1 << bit) != 0
    }

    private func setDay(_ bit: Int, on: Bool) {
        if on {
            weekdays |= 1 << bit
        } else {
            weekdays &= ~(1 << bit)
        }
    }

    private func itemRow(_ item: RecurringItem) -> some View {
        let resolved = RecurringLogging.resolve(item, in: context)
        return HStack(spacing: 12) {
            FoodCategoryIconView(name: resolved.food?.categoryKey ?? FoodCategoryIcon.fallback)
            Text(resolved.food?.name ?? resolved.recipe?.name ?? "Alimento mancante")
            Spacer()
            Text(describe(item))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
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
                .diaryScreenStyle()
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
                        HStack(spacing: 12) {
                            FoodCategoryIconView(name: food.categoryKey ?? FoodCategoryIcon.fallback)
                            VStack(alignment: .leading) {
                                Text(food.name)
                                if let brand = food.brand {
                                    Text(brand).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .diaryScreenStyle()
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
