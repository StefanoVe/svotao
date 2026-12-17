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

/// Calories eaten against the budget, with the day's status (T025, T057, R10, FR-002, FR-003, FR-005, FR-006).
///
/// The whole card is one `NavigationLink` to the Daily Breakdown (R10, US6-1). The system disclosure chevron
/// shows that it navigates. The card's content is one VoiceOver element, and the link's hint says what it opens.
/// The ring is decorative and hidden by `ProgressRing`.
struct GoalCardView: View {
    let summary: DaySummary
    /// Active energy of `summary.day`. It must be the same value `DiaryDayContent` uses, so the breakdown's budget
    /// matches this card (US1-6). `DaySummary` does not keep it apart from the budget, so it is passed in.
    let activeEnergyKcal: Double

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 48
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The card with the active energy that `DiaryDayContent` passes. Without it the breakdown would use 0 active
    /// energy, so pass `activeEnergyKcal` whenever the card is built.
    init(summary: DaySummary) {
        self.init(summary: summary, activeEnergyKcal: 0)
    }

    init(summary: DaySummary, activeEnergyKcal: Double) {
        self.summary = summary
        self.activeEnergyKcal = activeEnergyKcal
    }

    private var eatenKcal: Int { Int(summary.kcal.eaten.rounded()) }
    private var budgetKcal: Int? { summary.kcal.target.map { Int($0.rounded()) } }

    var body: some View {
        NavigationLink {
            DailyBreakdownView(day: summary.day, activeEnergyKcal: activeEnergyKcal)
        } label: {
            // At accessibility sizes the ring goes on top and the text gets the full row width, so numbers never
            // wrap inside a narrow column (CR1). The ring is capped at 64 pt.
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        ring
                        textBlock
                    }
                } else {
                    HStack(alignment: .center, spacing: 16) {
                        ring
                        textBlock
                        Spacer(minLength: 0)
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

    private var ring: some View {
        ProgressRing(progress: summary.kcal.ringProgress, color: Color("RingEnergy"), lineWidth: 6)
            .frame(width: min(ringSize, 64), height: min(ringSize, 64))
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            amountView
                .font(.title3.bold())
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
            } else {
                Text("\(eatenKcal, format: .number) / \(budgetKcal, format: .number) kcal")
            }
        } else {
            Text("\(eatenKcal, format: .number) kcal")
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
