import NutritionCore
import SwiftUI

/// Protein, carbs and fat for the day, one tile each (T026, R10, FR-004, FR-005, FR-006, FR-030).
/// Each tile is one VoiceOver element with the sentence from contracts/diary-ui.md › Macro tiles.
/// Tiles sit side by side, and stack vertically at accessibility text sizes.
struct MacroTilesView: View {
    let summary: DaySummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let protein = MacroTile(
            progress: summary.protein, identifier: "diary.macro.protein",
            name: String(localized: "diary.nutrient.protein", defaultValue: "Proteine"),
            color: Color("RingProtein"))
        let carbs = MacroTile(
            progress: summary.carbs, identifier: "diary.macro.carbs",
            name: String(localized: "diary.nutrient.carbs", defaultValue: "Carboidrati"),
            color: Color("RingCarbs"))
        let fat = MacroTile(
            progress: summary.fat, identifier: "diary.macro.fat",
            name: String(localized: "diary.nutrient.fat", defaultValue: "Grassi"),
            color: Color("RingFat"))

        if dynamicTypeSize >= .accessibility1 {
            VStack(spacing: 8) {
                protein
                carbs
                fat
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                protein.frame(maxWidth: .infinity)
                carbs.frame(maxWidth: .infinity)
                fat.frame(maxWidth: .infinity)
            }
        }
    }
}

/// One macro tile. `MacroProgress` decides the word and the amount (data-model.md `MacroProgress.state`).
private struct MacroTile: View {
    let progress: MacroProgress
    let identifier: String
    let name: String
    let color: Color

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 32

    /// The number shown: grams left, grams over, or grams eaten when there is no target.
    private var amount: Int {
        switch progress.state {
        case .left(let value), .over(let value): value
        case .noTarget(let eaten): eaten
        }
    }

    private var isOver: Bool {
        if case .over = progress.state { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 4) {
            ProgressRing(progress: progress.ringProgress, color: color, lineWidth: 4)
                .frame(width: ringSize, height: ringSize)

            Text("\(amount, format: .number) g")
                .font(.headline)
                .monospacedDigit()

            wordView

            Text(name)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var wordView: some View {
        switch progress.state {
        case .left:
            Text("rimasti")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .over:
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(Color("Warning"))
                    .accessibilityHidden(true)
                Text("oltre")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .noTarget:
            // No target: only the grams eaten are shown, with no word.
            EmptyView()
        }
    }

    /// VoiceOver sentence (contracts/diary-ui.md › Macro tiles). Integers use `%lld`, the name `%@`.
    private var accessibilityText: String {
        switch progress.state {
        case .left(let value):
            String(localized: "\(name), \(value) grammi rimasti")
        case .over(let value):
            String(localized: "\(name), \(value) grammi oltre l'obiettivo")
        case .noTarget(let eaten):
            String(localized: "\(name), \(eaten) grammi")
        }
    }
}
