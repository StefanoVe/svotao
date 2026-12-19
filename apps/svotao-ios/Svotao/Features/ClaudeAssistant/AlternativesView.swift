import FoodLookup
import MealAssistant
import NutritionCore
import SwiftUI

struct AlternativesView: View {
    @State private var isRefining = false
    @State private var refineText = ""
    @FocusState private var isRefineFocused: Bool
    private let foodName: String
    private let index: Int
    private let grams: Double?
    private let candidates: [Candidate]
    private let onPick: (Candidate) -> Void
    private let onSearchAgain: (String?) -> Void
    private let onEstimateAnyway: () -> Void
    private let onManualSearch: () -> Void

    init(
        foodName: String,
        index: Int,
        grams: Double?,
        candidates: [Candidate],
        onPick: @escaping (Candidate) -> Void,
        onSearchAgain: @escaping (String?) -> Void = { _ in },
        onEstimateAnyway: @escaping () -> Void = {},
        onManualSearch: @escaping () -> Void = {}
    ) {
        self.foodName = foodName
        self.index = index
        self.grams = grams
        self.candidates = candidates
        self.onPick = onPick
        self.onSearchAgain = onSearchAgain
        self.onEstimateAnyway = onEstimateAnyway
        self.onManualSearch = onManualSearch
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Altre proposte per \"\(foodName)\"")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(candidates.enumerated()), id: \.element.id) { position, candidate in
                alternativeRow(candidate, position: position)
                if position < candidates.count - 1 {
                    Divider()
                }
            }
            if candidates.count < 3 {
                Text("Nessun'altra proposta")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            refineSection
            actionsRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.card.\(index).alternatives")
    }

    private func alternativeRow(_ candidate: Candidate, position: Int) -> some View {
        let kcal = grams.map { candidate.nutrients.forAmount($0).kcal }
        return Button {
            isRefineFocused = false
            onPick(candidate)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(candidate.name)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        if let brand = candidate.brand {
                            Text(brand)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        SourceBadge(provider: candidate.provider)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let kcal {
                    Text("\(kcal, format: .number.precision(.fractionLength(0))) kcal")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                candidate.name,
                candidate.brand,
                FoodFigures.sourceTitle(candidate.provider),
                kcal.map { "\($0.formatted(.number.precision(.fractionLength(0)))) kcal" },
            ]
            .compactMap { $0 }
            .joined(separator: ", ")
        )
        .accessibilityIdentifier("assistant.card.\(index).alt.\(position)")
    }

    @ViewBuilder
    private var refineSection: some View {
        if isRefining {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Precisa (facoltativo)", text: $refineText)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .focused($isRefineFocused)
                    .onSubmit(runSearchAgain)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("assistant.card.\(index).refine")
                HStack {
                    Spacer(minLength: 0)
                    Button("Cerca", action: runSearchAgain)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .accessibilityIdentifier("assistant.card.\(index).searchAgain.go")
                }
            }
        }
    }

    private var actionsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                searchAgainButton
                estimateButton
                manualButton
            }
            VStack(alignment: .leading, spacing: 8) {
                searchAgainButton
                estimateButton
                manualButton
            }
        }
    }

    private var searchAgainButton: some View {
        Button("Cerca ancora") {
            isRefining = true
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("assistant.card.\(index).searchAgain")
    }

    private var estimateButton: some View {
        Button(action: onEstimateAnyway) {
            Text("Stima comunque")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(index).estimate")
    }

    private var manualButton: some View {
        Button(action: onManualSearch) {
            Text("Cerca a mano")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("assistant.card.\(index).manual")
    }

    private func runSearchAgain() {
        isRefineFocused = false
        let trimmed = refineText.trimmingCharacters(in: .whitespacesAndNewlines)
        onSearchAgain(trimmed.isEmpty ? nil : trimmed)
    }
}
