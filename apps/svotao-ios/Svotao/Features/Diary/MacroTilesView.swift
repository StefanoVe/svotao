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
            color: Color("RingProtein"), symbol: "dumbbell.fill")
        let carbs = MacroTile(
            progress: summary.carbs, identifier: "diary.macro.carbs",
            name: String(localized: "diary.nutrient.carbs", defaultValue: "Carboidrati"),
            color: Color("RingCarbs"), symbol: "bolt.fill")
        let fat = MacroTile(
            progress: summary.fat, identifier: "diary.macro.fat",
            name: String(localized: "diary.nutrient.fat", defaultValue: "Grassi"),
            color: Color("RingFat"), symbol: "oval.fill")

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
    let symbol: String

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 60
    @ScaledMetric(relativeTo: .caption) private var nameRowHeight: CGFloat = 20

    /// The number shown: the grams logged for the day, whatever the state.
    private var amount: Int { Int(progress.eaten.rounded()) }

    private var isOver: Bool {
        if case .over = progress.state { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 6) {
            Text("\(amount, format: .number) g")
                .font(.title3.bold())
                .monospacedDigit()

            HStack(spacing: 3) {
                Text(name)
                    .font(.caption)
                wordView
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            // Same row height with or without the warning icon, so the rings line up across tiles.
            .frame(minHeight: nameRowHeight)

            GaugeRing(progress: progress.ringProgress, color: color, lineWidth: 8) {
                GaugeIcon(systemName: symbol, foreground: color, background: Color(.tertiarySystemFill), size: ringSize * 0.38)
            }
            .frame(width: ringSize, height: ringSize)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var wordView: some View {
        switch progress.state {
        case .left:
            // Within the target: only the name is shown, with no word.
            EmptyView()
        case .over:
            // Over the target: the warning icon only, the number is the grams logged.
            Image(systemName: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color("Warning"))
                .accessibilityHidden(true)
        case .noTarget:
            // No target: only the grams eaten are shown, with no word.
            EmptyView()
        }
    }

    /// VoiceOver sentence (contracts/diary-ui.md › Macro tiles). Integers use `%lld`, the name `%@`.
    private var accessibilityText: String {
        switch progress.state {
        case .left:
            String(localized: "\(name), \(amount) grammi registrati")
        case .over(let value):
            String(localized: "\(name), \(amount) grammi registrati, \(value) oltre l'obiettivo")
        case .noTarget(let eaten):
            String(localized: "\(name), \(eaten) grammi")
        }
    }
}
