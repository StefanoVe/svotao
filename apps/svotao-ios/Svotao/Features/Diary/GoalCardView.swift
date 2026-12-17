import NutritionCore
import SwiftUI

/// The day's status line, shared by the navigation subtitle and the goal card (contracts/diary-ui.md › Header).
/// Visible numbers use `format: .number` with `%@` keys (R15). The `Int` in the VoiceOver label uses `%lld`.
enum DiaryStatusText {
    static func line(for status: DayStatus) -> String {
        switch status {
        case .left(let value):
            String(localized: "\(value.formatted(.number)) kcal rimaste")
        case .over(let value):
            String(localized: "\(value.formatted(.number)) kcal oltre l'obiettivo")
        case .noTarget(let eaten):
            String(localized: "\(eaten.formatted(.number)) kcal mangiate")
        }
    }
}

/// One colored arc of a segmented ring, as fractions of the full ring (0...1).
struct GaugeSegment: Identifiable, Equatable {
    let id: String
    let color: Color
    let from: Double
    let to: Double
}

/// A gauge ring split into colored arcs: a faint track, then one arc per segment, each with its own Liquid Glass
/// layer, and an icon in the middle. The owner carries the accessibility label.
struct SegmentedGaugeRing<Icon: View>: View {
    let segments: [GaugeSegment]
    let lineWidth: CGFloat
    @ViewBuilder let icon: () -> Icon

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            GaugeBand(progress: 1, lineWidth: lineWidth)
                .fill(Color.secondary.opacity(0.15))
            ForEach(segments) { segment in
                let band = GaugeBand(progress: segment.to, lineWidth: lineWidth, from: segment.from)
                band.fill(segment.color)
                Color.clear
                    .glassEffect(.regular.tint(segment.color), in: band)
            }
            icon()
        }
        .animation(reduceMotion ? nil : .snappy, value: segments)
        .accessibilityHidden(true)
    }
}

/// Calories eaten against the budget, with the day's status (T025, T057, R10, FR-002, FR-003, FR-005, FR-006).
///
/// The whole card is one `NavigationLink` to the Daily Breakdown (R10, US6-1). The system disclosure chevron
/// shows that it navigates. The card's content is one VoiceOver element, and the link's hint says what it opens.
/// The ring is decorative and hidden by `GaugeRing`.
struct GoalCardView: View {
    let summary: DaySummary
    /// Active energy of `summary.day`. It must be the same value `DiaryDayContent` uses, so the breakdown's budget
    /// matches this card (US1-6). `DaySummary` does not keep it apart from the budget, so it is passed in.
    let activeEnergyKcal: Double
    /// Kcal eaten per meal slot of `summary.day`. The ring is split into one colored arc per slot. Empty means no arcs.
    var slotKcal: [MealSlot: Int] = [:]

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 88
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The card with the active energy that `DiaryDayContent` passes. Without it the breakdown would use 0 active
    /// energy, so pass `activeEnergyKcal` whenever the card is built.
    init(summary: DaySummary, slotKcal: [MealSlot: Int] = [:]) {
        self.init(summary: summary, activeEnergyKcal: 0, slotKcal: slotKcal)
    }

    init(summary: DaySummary, activeEnergyKcal: Double, slotKcal: [MealSlot: Int] = [:]) {
        self.summary = summary
        self.activeEnergyKcal = activeEnergyKcal
        self.slotKcal = slotKcal
    }

    private var eatenKcal: Int { Int(summary.kcal.eaten.rounded()) }
    private var budgetKcal: Int? { summary.kcal.target.map { Int($0.rounded()) } }

    var body: some View {
        NavigationLink {
            DailyBreakdownView(day: summary.day, activeEnergyKcal: activeEnergyKcal)
        } label: {
            // At accessibility sizes the ring goes below the text and the text gets the full row width, so numbers
            // never wrap inside a narrow column (CR1). The ring is capped at 120 pt.
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        textBlock
                        ring
                    }
                } else {
                    HStack(alignment: .center, spacing: 16) {
                        textBlock
                        Spacer(minLength: 0)
                        ring
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
        }
        .accessibilityHint(Text(String(localized: "Apre il dettaglio del giorno")))
        .accessibilityIdentifier("diary.goalCard")
    }

    /// One arc per meal slot in `MealSlot.allCases` order. Each arc is the slot's kcal as a fraction of the budget,
    /// or of the total eaten when there is no budget. The arcs stop at a full ring.
    private var slotSegments: [GaugeSegment] {
        let total = MealSlot.allCases.reduce(0) { $0 + max(slotKcal[$1] ?? 0, 0) }
        let denominator: Double
        if let budget = summary.kcal.target, budget > 0 {
            denominator = budget
        } else {
            denominator = Double(total)
        }
        guard denominator > 0 else { return [] }
        var cursor = 0.0
        var result: [GaugeSegment] = []
        for slot in MealSlot.allCases {
            let kcal = Double(max(slotKcal[slot] ?? 0, 0))
            guard kcal > 0, cursor < 1 else { continue }
            let end = min(cursor + kcal / denominator, 1)
            result.append(GaugeSegment(id: String(describing: slot), color: slot.tint, from: cursor, to: end))
            cursor = end
        }
        return result
    }

    private var ring: some View {
        let size = min(ringSize, 120)
        return SegmentedGaugeRing(segments: slotSegments, lineWidth: 12) {
            GaugeIcon(systemName: "flame.fill", foreground: Color(.systemBackground), background: .primary, size: size * 0.4)
        }
        .frame(width: size, height: size)
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "diary.goal.title", defaultValue: "Obiettivo di oggi"))
                .font(.headline)
            amountView
                .monospacedDigit()
            statusView
        }
    }

    /// Visible numbers use `format: .number` with `%@` keys, so they are grouped ("2.150 / 2.172 kcal").
    /// At accessibility sizes the budget part goes on its own line after the slash, so a number never breaks (CR1).
    @ViewBuilder
    private var amountView: some View {
        if let budgetKcal {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    Text(eatenKcal, format: .number)
                    Text(String(localized: "/ \(budgetKcal.formatted(.number)) kcal"))
                }
                .font(.title.bold())
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(eatenKcal, format: .number)
                        .font(.largeTitle.bold())
                    Text("/\(budgetKcal, format: .number)")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text("\(eatenKcal, format: .number) kcal")
                .font(.largeTitle.bold())
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch summary.status {
        case .left:
            Text(DiaryStatusText.line(for: summary.status))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .noTarget:
            // Without a target the card is the ring, "{eaten} kcal" and the profile line only (M5, contract).
            EmptyView()
        case .over:
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(Color("Warning"))
                    .accessibilityHidden(true)
                Text(DiaryStatusText.line(for: summary.status))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        if summary.budgetKcal == nil {
            Text(String(localized: "diary.goal.completeProfile", defaultValue: "Completa il profilo per vedere gli obiettivi."))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// VoiceOver sentence for each state (contracts/diary-ui.md › Goal card). Integers use `%lld`.
    private var accessibilityText: String {
        switch summary.status {
        case .left(let left):
            String(localized: "Calorie, \(eatenKcal) su \(budgetKcal ?? 0), \(left) rimaste")
        case .over(let over):
            String(localized: "Calorie, \(eatenKcal) su \(budgetKcal ?? 0), \(over) oltre l'obiettivo")
        case .noTarget(let eaten):
            String(localized: "Calorie, \(eaten) mangiate")
        }
    }
}
