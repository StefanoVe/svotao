import NutritionCore
import SwiftUI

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

struct GaugeSegment: Identifiable, Equatable {
    let id: String
    let color: Color
    let from: Double
    let to: Double
}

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

struct GoalCardView: View {
    let summary: DaySummary
    let activeEnergyKcal: Double
    var slotKcal: [MealSlot: Int] = [:]

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 88
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
