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
        VStack(spacing: 0) {
            header
            ForEach(foods) { food in
                Divider()
                row(for: food)
            }
            Divider()
            footer
        }
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        Text("\(remainingFoods.count) alimenti · \(totalKcal) kcal")
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
    }

    @ViewBuilder
    private func row(for food: RequestedFood) -> some View {
        if isRemoved(food) {
            removedRow(for: food)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                FoodSummaryView(
                    figures: FoodFigures(
                        food: food,
                        isAIEstimateFood: aiEstimateFoodIndices.contains(food.index)
                    ),
                    index: food.index
                )
                FoodPortionControl(
                    portion: food.portion,
                    candidate: food.chosen,
                    index: food.index,
                    onChange: { onPortionChange(food.index, $0) }
                )
                FoodWhenControl(
                    meal: food.meal,
                    day: food.day,
                    diaryDay: diaryDay,
                    latestDay: latestDay,
                    index: food.index,
                    onMealChange: { onMealChange(food.index, $0) },
                    onDayChange: { onDayChange(food.index, $0) }
                )
                if food.state == .alternatives {
                    alternatives(for: food)
                }
                if food.state == .error {
                    errorSection(for: food)
                }
                if food.state == .busy {
                    FoodBusyIndicator(index: food.index, label: busyLabel)
                } else {
                    rowActions(for: food)
                }
            }
            .padding(14)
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
        .padding(14)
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
        .frame(minHeight: 44)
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
        VStack(alignment: .leading, spacing: 8) {
            Text("Una fonte non ha risposto: niente stima automatica.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("assistant.card.\(food.index).error")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    errorActionButtons(for: food)
                }
                VStack(alignment: .leading, spacing: 4) {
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
        .frame(minHeight: 44)
        .accessibilityIdentifier("assistant.card.\(food.index).retry")
        Button("Stima comunque") {
            onEstimateAnyway(food.index)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityIdentifier("assistant.card.\(food.index).estimate")
        Button("Cerca a mano") {
            onManualSearch(food.index)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityIdentifier("assistant.card.\(food.index).manual")
    }

    private func rowActions(for food: RequestedFood) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                rejectButton(for: food)
                Spacer(minLength: 0)
                removeButton(for: food)
            }
            VStack(alignment: .leading, spacing: 8) {
                rejectButton(for: food)
                removeButton(for: food)
            }
        }
    }

    @ViewBuilder
    private func rejectButton(for food: RequestedFood) -> some View {
        if [FoodCardState.proposed, .estimate].contains(food.state) {
            Button("No") {
                onReject(food.index)
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("assistant.card.\(food.index).no")
        }
    }

    private func removeButton(for food: RequestedFood) -> some View {
        Button("Rimuovi") {
            onRemove(food.index)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityIdentifier("assistant.card.\(food.index).remove")
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(action: onLog) {
                Text("OK, registra \(remainingFoods.count)")
            }
            .buttonStyle(.borderedProminent)
            .frame(minHeight: 44)
            .disabled(!canLog)
            .accessibilityIdentifier("assistant.multi.ok")
        }
        .padding(14)
    }

    private var remainingFoods: [RequestedFood] {
        foods.filter { !isRemoved($0) }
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
