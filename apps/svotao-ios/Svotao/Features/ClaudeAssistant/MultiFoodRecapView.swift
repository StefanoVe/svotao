import FoodLookup
import MealAssistant
import NutritionCore
import SwiftUI

struct MultiFoodRecapView: View {
    private let foods: [RequestedFood]
    private let diaryDay: Date
    private let latestDay: Date
    private let busyLabel: LocalizedStringResource
    private let aiEstimateFoodIndices: Set<Int>
    private let alternativesByFood: [Int: [Candidate]]
    private let onPortionChange: (Int, RequestedPortion) -> Void
    private let onMealChange: (Int, MealSlot) -> Void
    private let onDayChange: (Int, Date) -> Void
    private let onLog: () -> Void
    private let onReject: (Int) -> Void
    private let onRemove: (Int) -> Void
    private let onRestore: (Int) -> Void
    private let onPickAlternative: (Int, Candidate) -> Void
    private let onSearchAgain: (Int, String?) -> Void
    private let onEstimateAnyway: (Int) -> Void
    private let onManualSearch: (Int) -> Void
    private let onRetry: (Int) -> Void

    init(
        foods: [RequestedFood],
        diaryDay: Date,
        latestDay: Date,
        busyLabel: LocalizedStringResource = "Capisco la richiesta…",
        aiEstimateFoodIndices: Set<Int> = [],
        alternativesByFood: [Int: [Candidate]] = [:],
        onPortionChange: @escaping (Int, RequestedPortion) -> Void,
        onMealChange: @escaping (Int, MealSlot) -> Void,
        onDayChange: @escaping (Int, Date) -> Void,
        onLog: @escaping () -> Void,
        onReject: @escaping (Int) -> Void = { _ in },
        onRemove: @escaping (Int) -> Void = { _ in },
        onRestore: @escaping (Int) -> Void = { _ in },
        onPickAlternative: @escaping (Int, Candidate) -> Void = { _, _ in },
        onSearchAgain: @escaping (Int, String?) -> Void = { _, _ in },
        onEstimateAnyway: @escaping (Int) -> Void = { _ in },
        onManualSearch: @escaping (Int) -> Void = { _ in },
        onRetry: @escaping (Int) -> Void = { _ in }
    ) {
        self.foods = foods
        self.diaryDay = diaryDay
        self.latestDay = latestDay
        self.busyLabel = busyLabel
        self.aiEstimateFoodIndices = aiEstimateFoodIndices
        self.alternativesByFood = alternativesByFood
        self.onPortionChange = onPortionChange
        self.onMealChange = onMealChange
        self.onDayChange = onDayChange
        self.onLog = onLog
        self.onReject = onReject
        self.onRemove = onRemove
        self.onRestore = onRestore
        self.onPickAlternative = onPickAlternative
        self.onSearchAgain = onSearchAgain
        self.onEstimateAnyway = onEstimateAnyway
        self.onManualSearch = onManualSearch
        self.onRetry = onRetry
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(alignment: .leading, spacing: 28) {
                ForEach(foods) { food in
                    row(for: food)
                }
            }
            footer
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        Text("\(foodCountTitle) · \(totalKcal) kcal")
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func row(for food: RequestedFood) -> some View {
        if isRemoved(food) {
            GroupedSection {
                removedRow(for: food)
            }
        } else {
            let figures = FoodFigures(food: food, isAIEstimateFood: aiEstimateFoodIndices.contains(food.index))
            VStack(alignment: .leading, spacing: 14) {
                GroupedSection {
                    FoodSummaryView(figures: figures, index: food.index)
                }
                GroupedSection("Quantità") {
                    FoodPortionControl(
                        portion: food.portion,
                        candidate: food.chosen,
                        index: food.index,
                        onChange: { onPortionChange(food.index, $0) }
                    )
                }
                GroupedSection("Pasto") {
                    FoodWhenControl(
                        meal: food.meal,
                        day: food.day,
                        diaryDay: diaryDay,
                        latestDay: latestDay,
                        index: food.index,
                        onMealChange: { onMealChange(food.index, $0) },
                        onDayChange: { onDayChange(food.index, $0) }
                    )
                }
                GroupedSection("Valori") {
                    FoodValuesView(nutrients: figures.nutrients)
                }
                if food.state == .alternatives {
                    GroupedSection {
                        alternatives(for: food)
                    }
                }
                if food.state == .error {
                    GroupedSection {
                        errorSection(for: food)
                    }
                }
                if food.state == .busy {
                    GroupedSection {
                        FoodBusyIndicator(index: food.index, label: busyLabel)
                    }
                } else {
                    GroupedSection {
                        rowActions(for: food)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(figures.name)
        }
    }

    private func removedRow(for food: RequestedFood) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                removedLabel
                Spacer(minLength: 0)
                restoreButton(for: food)
            }
            VStack(alignment: .leading, spacing: 8) {
                removedLabel
                restoreButton(for: food)
            }
        }
    }

    private var removedLabel: some View {
        Text("Rimosso")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    private func restoreButton(for food: RequestedFood) -> some View {
        Button("Ripristina") {
            onRestore(food.index)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .accessibilityIdentifier("assistant.card.\(food.index).restore")
    }

    private func alternatives(for food: RequestedFood) -> some View {
        AlternativesView(
            foodName: FoodFigures(food: food).name,
            index: food.index,
            grams: food.portion.grams,
            candidates: alternativesByFood[food.index] ?? [],
            onPick: { onPickAlternative(food.index, $0) },
            onSearchAgain: { onSearchAgain(food.index, $0) },
            onEstimateAnyway: { onEstimateAnyway(food.index) },
            onManualSearch: { onManualSearch(food.index) }
        )
    }

    private func errorSection(for food: RequestedFood) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Una fonte non ha risposto: niente stima automatica.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("assistant.card.\(food.index).error")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    errorActionButtons(for: food)
                }
                VStack(alignment: .leading, spacing: 8) {
                    errorActionButtons(for: food)
                }
            }
        }
    }

    @ViewBuilder
    private func errorActionButtons(for food: RequestedFood) -> some View {
        Button("Riprova") {
            onRetry(food.index)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("assistant.card.\(food.index).retry")
        Button {
            onEstimateAnyway(food.index)
        } label: {
            Text("Stima comunque")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(food.index).estimate")
        Button {
            onManualSearch(food.index)
        } label: {
            Text("Cerca a mano")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(food.index).manual")
    }

    private func rowActions(for food: RequestedFood) -> some View {
        VStack(spacing: 10) {
            rejectButton(for: food)
            removeButton(for: food)
        }
    }

    @ViewBuilder
    private func rejectButton(for food: RequestedFood) -> some View {
        if [FoodCardState.proposed, .estimate].contains(food.state) {
            Button("No") {
                onReject(food.index)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Scarta proposta")
            .accessibilityIdentifier("assistant.card.\(food.index).no")
        }
    }

    private func removeButton(for food: RequestedFood) -> some View {
        Button {
            onRemove(food.index)
        } label: {
            Text("Rimuovi")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("assistant.card.\(food.index).remove")
    }

    private var footer: some View {
        Button(action: onLog) {
            Label("Registra \(remainingFoods.count)", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!canLog)
        .accessibilityLabel("Registra \(foodCountTitle)")
        .accessibilityIdentifier("assistant.multi.ok")
    }

    private var remainingFoods: [RequestedFood] {
        foods.filter { !isRemoved($0) }
    }

    private var foodCountTitle: String {
        remainingFoods.count == 1 ? "1 alimento" : "\(remainingFoods.count) alimenti"
    }

    private var totalKcal: Int {
        let kcal = remainingFoods.reduce(0.0) { total, food in
            total + (FoodFigures(food: food).nutrients?.kcal ?? 0)
        }
        return Int(kcal.rounded())
    }

    private var canLog: Bool {
        !remainingFoods.isEmpty
            && remainingFoods.allSatisfy { [FoodCardState.proposed, .estimate].contains($0.state) }
    }

    private func isRemoved(_ food: RequestedFood) -> Bool {
        if case .removed = food.state { return true }
        return false
    }
}

struct FoodBusyIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let index: Int
    private let label: LocalizedStringResource

    init(index: Int, label: LocalizedStringResource) {
        self.index = index
        self.label = label
    }

    var body: some View {
        HStack(spacing: 12) {
            indicator
            Text(label)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("assistant.card.\(index).busy")
    }

    @ViewBuilder
    private var indicator: some View {
        if reduceMotion {
            Image(systemName: "ellipsis")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        } else {
            ProgressView()
                .accessibilityHidden(true)
        }
    }
}

#Preview("Due alimenti") {
    MultiFoodRecapView(
        foods: [.previewSoffio, .previewApple],
        diaryDay: .now,
        latestDay: .now,
        onPortionChange: { _, _ in },
        onMealChange: { _, _ in },
        onDayChange: { _, _ in },
        onLog: {}
    )
}

private extension RequestedFood {
    static var previewSoffio: RequestedFood {
        RequestedFood(
            index: 0,
            query: "soffio pistacchio",
            displayName: "Soffio alla granella di pistacchio",
            portion: RequestedPortion(quantity: 1, unit: .serving, grams: 30, portionAssumed: true),
            meal: .dinner,
            day: .now,
            origin: .text,
            chosen: SearchCandidate(
                provider: .yazio,
                name: "Soffio alla granella di pistacchio",
                brand: "Marca",
                productId: "preview-soffio",
                basis: .per100g,
                nutrients: Nutrients(kcal: 520, fat: 26, carbs: 57, protein: 6.7),
                servings: [Serving(label: "porzione", grams: 30)]
            ),
            state: .proposed
        )
    }

    static var previewApple: RequestedFood {
        RequestedFood(
            index: 1,
            query: "mela",
            displayName: "Mela",
            portion: RequestedPortion(quantity: 180, unit: .g, grams: 180, portionAssumed: false),
            meal: .dinner,
            day: .now,
            origin: .text,
            chosen: SearchCandidate(
                provider: .library,
                name: "Mela",
                productId: "preview-apple",
                basis: .per100g,
                nutrients: Nutrients(kcal: 52, fat: 0.2, carbs: 14, protein: 0.3)
            ),
            state: .proposed
        )
    }
}
