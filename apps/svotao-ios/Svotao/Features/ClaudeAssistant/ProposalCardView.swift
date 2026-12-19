import FoodLookup
import MealAssistant
import NutritionCore
import SwiftUI

struct ProposalCardView: View {
    private let food: RequestedFood
    private let diaryDay: Date
    private let latestDay: Date
    private let isAIEstimateFood: Bool
    private let onPortionChange: (RequestedPortion) -> Void
    private let onMealChange: (MealSlot) -> Void
    private let onDayChange: (Date) -> Void
    private let onLog: () -> Void
    private let alternatives: [Candidate]
    private let onReject: () -> Void
    private let onPickAlternative: (Candidate) -> Void
    private let onSearchAgain: (String?) -> Void
    private let onEstimateAnyway: () -> Void
    private let onManualSearch: () -> Void
    private let onRetry: () -> Void

    init(
        food: RequestedFood,
        diaryDay: Date,
        latestDay: Date,
        isAIEstimateFood: Bool = false,
        alternatives: [Candidate] = [],
        onPortionChange: @escaping (RequestedPortion) -> Void,
        onMealChange: @escaping (MealSlot) -> Void,
        onDayChange: @escaping (Date) -> Void,
        onLog: @escaping () -> Void,
        onReject: @escaping () -> Void = {},
        onPickAlternative: @escaping (Candidate) -> Void = { _ in },
        onSearchAgain: @escaping (String?) -> Void = { _ in },
        onEstimateAnyway: @escaping () -> Void = {},
        onManualSearch: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {}
    ) {
        self.food = food
        self.diaryDay = diaryDay
        self.latestDay = latestDay
        self.isAIEstimateFood = isAIEstimateFood
        self.alternatives = alternatives
        self.onPortionChange = onPortionChange
        self.onMealChange = onMealChange
        self.onDayChange = onDayChange
        self.onLog = onLog
        self.onReject = onReject
        self.onPickAlternative = onPickAlternative
        self.onSearchAgain = onSearchAgain
        self.onEstimateAnyway = onEstimateAnyway
        self.onManualSearch = onManualSearch
        self.onRetry = onRetry
    }

    var body: some View {
        let figures = FoodFigures(food: food, isAIEstimateFood: isAIEstimateFood)
        VStack(spacing: 14) {
            GroupedSection {
                FoodSummaryView(figures: figures, index: food.index)
                if let estimateNote {
                    Text(estimateNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("assistant.card.\(food.index).estimateNote")
                }
            }
            GroupedSection("Quantità") {
                FoodPortionControl(
                    portion: food.portion,
                    candidate: food.chosen,
                    index: food.index,
                    onChange: onPortionChange
                )
            }
            GroupedSection("Pasto") {
                FoodWhenControl(
                    meal: food.meal,
                    day: food.day,
                    diaryDay: diaryDay,
                    latestDay: latestDay,
                    index: food.index,
                    onMealChange: onMealChange,
                    onDayChange: onDayChange
                )
            }
            GroupedSection("Valori") {
                FoodValuesView(nutrients: figures.nutrients)
            }
            decisionSection
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var decisionSection: some View {
        switch food.state {
        case .alternatives:
            GroupedSection {
                AlternativesView(
                    foodName: FoodFigures(food: food).name,
                    index: food.index,
                    grams: food.portion.grams,
                    candidates: alternatives,
                    onPick: onPickAlternative,
                    onSearchAgain: onSearchAgain,
                    onEstimateAnyway: onEstimateAnyway,
                    onManualSearch: onManualSearch
                )
            }
        case .error:
            GroupedSection {
                errorSection
            }
        case .proposed:
            GroupedSection {
                decisionButtons
                estimateAnywayButton
            }
        default:
            GroupedSection {
                decisionButtons
            }
        }
    }

    private var decisionButtons: some View {
        VStack(spacing: 10) {
            logButton
            rejectButton
        }
    }

    private var logButton: some View {
        Button(action: onLog) {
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
        .accessibilityIdentifier("assistant.card.\(food.index).ok")
    }

    private var rejectButton: some View {
        Button("No", action: onReject)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .disabled(!canLog)
            .accessibilityLabel("Scarta proposta")
            .accessibilityIdentifier("assistant.card.\(food.index).no")
    }

    private var estimateAnywayButton: some View {
        Button(action: onEstimateAnyway) {
            Text("Stima comunque")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(food.index).estimate")
    }

    private var errorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Una fonte non ha risposto: niente stima automatica.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("assistant.card.\(food.index).error")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    errorActionButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    errorActionButtons
                }
            }
        }
    }

    @ViewBuilder
    private var errorActionButtons: some View {
        Button("Riprova", action: onRetry)
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("assistant.card.\(food.index).retry")
        Button(action: onEstimateAnyway) {
            Text("Stima comunque")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(food.index).estimate")
        Button(action: onManualSearch) {
            Text("Cerca a mano")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(food.index).manual")
    }

    private var estimateNote: LocalizedStringKey? {
        guard food.state == .estimate, let estimate = food.estimate, estimate.automatic else { return nil }
        let asked = estimate.sourcesAsked
        if asked.contains(.yazio), asked.contains(.openFoodFacts) {
            return "Non trovato su YAZIO né Open Food Facts: valori stimati"
        }
        if asked.contains(.openFoodFacts) {
            return "Non trovato su Open Food Facts: valori stimati"
        }
        return nil
    }

    private var canLog: Bool {
        [FoodCardState.proposed, .estimate].contains(food.state)
    }
}

struct FoodFigures {
    let name: String
    let brand: String?
    let provider: ProviderID?
    let showsEstimate: Bool
    let portion: RequestedPortion
    let nutrients: Nutrients?
    let categoryKey: String?

    init(food: RequestedFood, isAIEstimateFood: Bool = false) {
        portion = food.portion
        if food.state == .estimate, let estimate = food.estimate {
            name = estimate.name
            brand = nil
            provider = nil
            showsEstimate = true
            nutrients = estimate.per100.forAmount(food.portion.grams)
            categoryKey = nil
        } else if let chosen = food.chosen {
            name = chosen.name
            brand = chosen.brand
            provider = chosen.provider
            showsEstimate = isAIEstimateFood
            nutrients = chosen.nutrients.forAmount(food.portion.grams)
            categoryKey = chosen.categoryKey
        } else {
            name = food.displayName
            brand = nil
            provider = nil
            showsEstimate = isAIEstimateFood
            nutrients = nil
            categoryKey = nil
        }
    }

    var sourceLabel: String {
        if showsEstimate { return "Stima" }
        guard let provider else { return "" }
        return Self.sourceTitle(provider)
    }

    static func sourceTitle(_ provider: ProviderID) -> String {
        switch provider {
        case .library: return "Libreria"
        case .yazio: return "YAZIO"
        case .openFoodFacts: return "Open Food Facts"
        }
    }

    var accessibilitySummary: String {
        var parts = [name, sourceLabel, Self.portionDescription(portion)]
        if let nutrients {
            parts.append("\(nutrients.kcal.formatted(.number.precision(.fractionLength(0)))) kcal")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func portionDescription(_ portion: RequestedPortion) -> String {
        let quantity = portion.quantity.formatted(.number)
        switch portion.unit {
        case .g, .ml:
            return "\(quantity) \(unitTitle(portion.unit))"
        case .serving, .piece:
            let grams = portion.grams.formatted(.number.precision(.fractionLength(0...1)))
            return "\(quantity) \(unitTitle(portion.unit)) (\(grams) g)"
        }
    }

    static func unitTitle(_ unit: PortionUnit) -> String {
        switch unit {
        case .g: return "g"
        case .ml: return "ml"
        case .serving: return "porzione"
        case .piece: return "pezzo"
        }
    }
}

struct FoodSummaryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let figures: FoodFigures
    private let index: Int

    init(figures: FoodFigures, index: Int) {
        self.figures = figures
        self.index = index
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            FoodCategoryIconView(name: figures.categoryKey ?? FoodCategoryIcon.fallback)
            VStack(alignment: .leading, spacing: 4) {
                Text(figures.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                brandAndBadgeLayout {
                    if let brand = figures.brand {
                        Text(brand)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    badge
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(figures.accessibilitySummary)
        .accessibilityIdentifier("assistant.card.\(index)")
    }

    private func brandAndBadgeLayout<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            content()
        }
    }

    @ViewBuilder
    private var badge: some View {
        if figures.showsEstimate {
            EstimateBadge()
        } else if let provider = figures.provider {
            SourceBadge(provider: provider)
        }
    }
}

struct FoodValuesView: View {
    let nutrients: Nutrients?

    var body: some View {
        if let nutrients {
            LogValuesView(nutrients: nutrients)
        } else {
            Text("—")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

struct FoodPortionControl: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isEditing = false
    @State private var quantity: Double
    @FocusState private var isQuantityFocused: Bool
    private let portion: RequestedPortion
    private let candidate: Candidate?
    private let index: Int
    private let onChange: (RequestedPortion) -> Void

    init(
        portion: RequestedPortion,
        candidate: Candidate?,
        index: Int,
        onChange: @escaping (RequestedPortion) -> Void
    ) {
        self.portion = portion
        self.candidate = candidate
        self.index = index
        self.onChange = onChange
        _quantity = State(initialValue: portion.quantity)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) {
                    isEditing.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(portionTitle)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isEditing ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Porzione: \(portionTitle), modifica")
            .accessibilityValue(isEditing ? "espanso" : "compresso")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("assistant.card.\(index).portion")
            if portion.portionAssumed {
                Text("Porzione ipotizzata")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if isEditing {
                editor
            }
        }
        .onChange(of: quantity) { _, newValue in
            commit(newValue)
        }
        .onChange(of: portion.quantity) { _, newValue in
            quantity = newValue
        }
    }

    private var portionTitle: String {
        FoodFigures.portionDescription(portion)
    }

    private var editor: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                quantityField
                stepper
            }
            VStack(alignment: .leading, spacing: 8) {
                quantityField
                stepper
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fine") {
                    isQuantityFocused = false
                }
            }
        }
    }

    private var quantityField: some View {
        HStack(spacing: 8) {
            TextField("Quantità", value: $quantity, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
                .focused($isQuantityFocused)
                .frame(minWidth: 96, minHeight: 44)
            Text(FoodFigures.unitTitle(portion.unit))
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private var stepper: some View {
        Stepper("Quantità", value: $quantity, in: 1...9999, step: stepSize)
            .labelsHidden()
            .frame(minHeight: 44)
    }

    private var stepSize: Double {
        switch portion.unit {
        case .g, .ml: 10
        case .serving, .piece: 1
        }
    }

    private func commit(_ value: Double) {
        guard value > 0, let updated = PortionResolver.edited(quantity: value, unit: portion.unit, candidate: candidate)
        else { return }
        onChange(updated)
    }
}

struct FoodWhenControl: View {
    private let meal: MealSlot
    private let day: Date
    private let diaryDay: Date
    private let latestDay: Date
    private let index: Int
    private let onMealChange: (MealSlot) -> Void
    private let onDayChange: (Date) -> Void

    init(
        meal: MealSlot,
        day: Date,
        diaryDay: Date,
        latestDay: Date,
        index: Int,
        onMealChange: @escaping (MealSlot) -> Void,
        onDayChange: @escaping (Date) -> Void
    ) {
        self.meal = meal
        self.day = day
        self.diaryDay = diaryDay
        self.latestDay = latestDay
        self.index = index
        self.onMealChange = onMealChange
        self.onDayChange = onDayChange
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                mealMenu
                Spacer(minLength: 0)
                dayPicker
            }
            VStack(alignment: .leading, spacing: 8) {
                mealMenu
                dayPicker
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(whenSummary)
        .accessibilityIdentifier("assistant.card.\(index).when")
    }

    private var mealMenu: some View {
        Menu {
            Picker("Pasto", selection: Binding(get: { meal }, set: onMealChange)) {
                ForEach(MealSlot.allCases) { slot in
                    Text(slot.localizedName).tag(slot)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(mealTitle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .accessibilityLabel("Pasto: \(mealTitle)")
    }

    private var whenSummary: String {
        String(localized: "Pasto e giorno: \(meal.localizedName), \(day.formatted(date: .abbreviated, time: .omitted))")
    }

    private var dayPicker: some View {
        DatePicker(
            "Giorno",
            selection: Binding(get: { day }, set: onDayChange),
            in: ...latestDay,
            displayedComponents: .date
        )
        .labelsHidden()
        .datePickerStyle(.compact)
        .frame(minHeight: 44, alignment: .leading)
    }

    private var mealTitle: String {
        let isDiaryDay = Calendar.current.isDate(day, inSameDayAs: diaryDay)
        guard !isDiaryDay else { return meal.localizedName }
        return "\(meal.localizedName) · \(day.formatted(.dateTime.day().month(.abbreviated)))"
    }
}

#Preview("Proposta") {
    ProposalCardView(
        food: .previewProposal,
        diaryDay: .now,
        latestDay: .now,
        onPortionChange: { _ in },
        onMealChange: { _ in },
        onDayChange: { _ in },
        onLog: {}
    )
}

private extension RequestedFood {
    static var previewProposal: RequestedFood {
        RequestedFood(
            index: 0,
            query: "soffio pistacchio",
            displayName: "Soffio alla granella di pistacchio",
            portion: RequestedPortion(quantity: 1, unit: .serving, grams: 30, portionAssumed: true),
            meal: .dinner,
            day: .now,
            origin: .text,
            chosen: Candidate(
                provider: .yazio,
                name: "Soffio alla granella di pistacchio",
                brand: "Marca",
                productId: "preview",
                basis: .per100g,
                nutrients: Nutrients(
                    kcal: 520, fat: 26, carbs: 57, protein: 6.7),
                servings: [Serving(label: "porzione", grams: 30)]
            ),
            state: .proposed
        )
    }
}
