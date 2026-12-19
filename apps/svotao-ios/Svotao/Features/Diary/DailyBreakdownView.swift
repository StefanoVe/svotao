import NutritionCore
import SwiftData
import SwiftUI

struct DailyBreakdownView: View {
    let day: Date
    let activeEnergyKcal: Double

    @Query private var entries: [DiaryEntry]
    @Query private var waterLogs: [WaterLog]
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]

    init(day: Date, activeEnergyKcal: Double) {
        self.day = day
        self.activeEnergyKcal = activeEnergyKcal
        _entries = Query(DiaryFetch.entries(on: day))
        _waterLogs = Query(DiaryFetch.water(on: day))
    }

    private var target: TargetSet? {
        let start = Day.start(of: day)
        return targets.first { $0.effectiveFrom <= start }
    }

    private var summary: DaySummary {
        DaySummary.make(
            day: day,
            snapshots: entries.map(\.nutrientsSnapshot),
            target: target.map { targetValues($0) },
            activeEnergyKcal: activeEnergyKcal,
            waterMl: waterLogs.reduce(0) { $0 + $1.ml },
            calendar: .current)
    }

    private func targetValues(_ set: TargetSet) -> TargetValues {
        TargetValues(
            kcal: set.kcal, proteinG: set.proteinG, carbsG: set.carbsG,
            fatG: set.fatG, waterMl: set.waterMl)
    }

    var body: some View {
        let summary = self.summary
        DailyBreakdownContent(day: day, summary: summary)
            .equatable()
    }
}

private struct DailyBreakdownContent: View {
    let day: Date
    let summary: DaySummary

    @State private var showingTargets = false
    @ScaledMetric(relativeTo: .largeTitle) private var gaugeDiameter: CGFloat = 200
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    private var eatenKcal: Int { count(summary.kcal.eaten) }

    private var budgetKcal: Int? { summary.kcal.target.map { count($0) } }

    private var macroRows: [BreakdownRow] {
        [
            BreakdownRow(
                key: .nutrient(.protein), value: summary.protein.eaten,
                target: summary.protein.target, unit: .grams, colourRole: Color("RingProtein")),
            BreakdownRow(
                key: .nutrient(.carbs), value: summary.carbs.eaten,
                target: summary.carbs.target, unit: .grams, colourRole: Color("RingCarbs")),
            BreakdownRow(
                key: .nutrient(.fat), value: summary.fat.eaten,
                target: summary.fat.target, unit: .grams, colourRole: Color("RingFat")),
        ]
    }

    private var waterRow: BreakdownRow {
        BreakdownRow(
            key: .water, value: Double(summary.waterMl),
            target: Double(summary.waterTargetMl), unit: .millilitres, colourRole: nil)
    }

    private var waterFraction: Double {
        let target = waterRow.target ?? 0
        guard target > 0 else { return 0 }
        return min(max((waterRow.value ?? 0) / target, 0), 1)
    }

    private var otherRows: [BreakdownRow] {
        [NutrientKey.saturatedFat, .sugars, .fiber, .salt].map { key in
            BreakdownRow(
                key: .nutrient(key),
                value: summary.stated.contains(key) ? summary.totals[key] : nil,
                target: nil, unit: .grams, colourRole: nil)
        }
    }

    private var centreValue: String {
        if let budgetKcal {
            return "\(eatenKcal.formatted(.number)) / \(budgetKcal.formatted(.number))"
        }
        return eatenKcal.formatted(.number)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                calorieCard
                if waterEnabled {
                    waterCard
                }
                otherCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .accessibilityIdentifier("breakdown.screen")
        .navigationTitle(String(localized: "Dettaglio del giorno"))
        .navigationDestination(isPresented: $showingTargets) { TargetsView() }
        .navigationSubtitle(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground)))
    }

    private var calorieCard: some View {
        card {
            VStack(spacing: 20) {
                gaugeBlock
                HStack(spacing: 8) {
                    ForEach(macroRows, id: \.key) { row in
                        macroPill(row)
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) { editTargetsButton }
    }

    private var editTargetsButton: some View {
        Button {
            showingTargets = true
        } label: {
            Image(systemName: SvotaoAction.edit.systemImage ?? "pencil")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Modifica obiettivi"))
        .accessibilityIdentifier("breakdown.editTargets")
        .padding(6)
    }

    private var waterCard: some View {
        card {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "diary.water.title", defaultValue: "Acqua"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(count(waterRow.value ?? 0))/\(count(waterRow.target ?? 0)) ml")
                        .font(.title3.bold())
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                waterIndicator
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("Acqua, \(count(waterRow.value ?? 0)) su \(count(waterRow.target ?? 0)) millilitri"))
            .accessibilityIdentifier(identifier(for: waterRow.key))
        }
    }

    private var otherCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Altri valori")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(otherRows, id: \.key) { row in
                    otherRow(row)
                }
            }
        }
    }

    private var gaugeBlock: some View {
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        let diameter: CGFloat = isAccessibilitySize ? min(gaugeDiameter, 240) : gaugeDiameter
        let lineWidth: CGFloat = 18
        let progress = min(max(summary.kcal.ringProgress, 0), 1)
        let knobAngle = Angle.degrees(GaugeBand.startDegrees + GaugeBand.sweepDegrees * progress).radians
        let knobRadius = diameter / 2 - lineWidth / 2

        return VStack(spacing: 12) {
            ZStack {
                GaugeBand(progress: 1, lineWidth: lineWidth)
                    .fill(Color.secondary.opacity(0.15))
                GaugeBand(progress: progress, lineWidth: lineWidth)
                    .fill(Color("RingEnergy"))
                if progress > 0 {
                    knob
                        .offset(
                            x: knobRadius * CGFloat(cos(knobAngle)),
                            y: knobRadius * CGFloat(sin(knobAngle)))
                }
                VStack(spacing: 2) {
                    Text(centreValue)
                        .font(.largeTitle)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("Calorie")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 36)
            }
            .frame(width: diameter, height: diameter)
            .animation(reduceMotion ? nil : .snappy, value: progress)

            if case .over(let over) = summary.kcal.state {
                Label {
                    Text("\(over.formatted(.number)) kcal oltre l'obiettivo")
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Color("Warning"))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(gaugeLabel)
        .accessibilityIdentifier("breakdown.gauge")
    }

    private var knob: some View {
        Circle()
            .fill(Color("RingEnergy"))
            .frame(width: 26, height: 26)
            .overlay {
                Circle()
                    .fill(Color.white)
                    .frame(width: 12, height: 12)
            }
    }

    private var gaugeLabel: Text {
        switch summary.kcal.state {
        case .noTarget:
            Text("Calorie, \(eatenKcal) mangiate")
        case .left:
            Text("Calorie, \(eatenKcal) su \(budgetKcal ?? 0)")
        case .over(let over):
            Text("Calorie, \(eatenKcal) su \(budgetKcal ?? 0), \(over) oltre l'obiettivo")
        }
    }

    private func macroPill(_ row: BreakdownRow) -> some View {
        let tint = row.colourRole ?? .secondary
        return VStack(spacing: 8) {
            valueView(for: row)
                .font(.headline)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(tint.opacity(0.12)))
            Text(name(for: row.key))
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier(for: row.key))
    }

    private var waterIndicator: some View {
        let tint = Color.accentColor
        let fraction = waterFraction
        return ZStack {
            ProgressRing(progress: fraction, color: tint, lineWidth: 6)
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    Rectangle()
                        .fill(tint.opacity(0.12))
                    Rectangle()
                        .fill(tint.opacity(0.5))
                        .frame(height: geo.size.height * CGFloat(fraction))
                }
                .clipShape(Circle())
            }
            .padding(9)
            .animation(reduceMotion ? nil : .snappy, value: fraction)
        }
        .frame(width: 64, height: 64)
        .accessibilityHidden(true)
    }

    private func otherRow(_ row: BreakdownRow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon(for: row.key))
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(name(for: row.key))
            Spacer(minLength: 8)
            valueView(for: row)
                .font(.body.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier(for: row.key))
    }

    @ViewBuilder
    private func valueView(for row: BreakdownRow) -> some View {
        switch row.unit {
        case .millilitres:
            Text("\(count(row.value ?? 0), format: .number) / \(count(row.target ?? 0), format: .number) ml")
                .monospacedDigit()
        case .grams:
            if let value = row.value {
                if let target = row.target {
                    Text("\(amountText(value, key: row.key)) / \(amountText(target, key: row.key)) g")
                        .monospacedDigit()
                } else {
                    Text("\(amountText(value, key: row.key)) g")
                        .monospacedDigit()
                }
            } else {
                Text("—")
                    .accessibilityLabel(Text("non indicato"))
            }
        }
    }

    private func name(for key: BreakdownRow.Key) -> String {
        switch key {
        case .nutrient(.protein): String(localized: "diary.nutrient.protein", defaultValue: "Proteine")
        case .nutrient(.carbs): String(localized: "diary.nutrient.carbs", defaultValue: "Carboidrati")
        case .nutrient(.fat): String(localized: "diary.nutrient.fat", defaultValue: "Grassi")
        case .nutrient(.saturatedFat): String(localized: "Grassi saturi")
        case .nutrient(.sugars): String(localized: "Zuccheri")
        case .nutrient(.fiber): String(localized: "Fibre")
        case .nutrient(.salt): String(localized: "Sale")
        case .nutrient, .water: ""
        }
    }

    private func icon(for key: BreakdownRow.Key) -> String {
        switch key {
        case .nutrient(.saturatedFat): "drop"
        case .nutrient(.sugars): "cube"
        case .nutrient(.fiber): "leaf"
        case .nutrient(.salt): "circle.grid.3x3"
        default: "circle"
        }
    }

    private func identifier(for key: BreakdownRow.Key) -> String {
        switch key {
        case .nutrient(let nutrient): "breakdown.row.\(nutrient.rawValue)"
        case .water: "breakdown.row.water"
        }
    }

    private func amountText(_ value: Double, key: BreakdownRow.Key) -> String {
        let oneDecimal: Bool
        switch key {
        case .nutrient(.salt): oneDecimal = true
        case .nutrient(.saturatedFat), .nutrient(.sugars), .nutrient(.fiber): oneDecimal = value < 10
        default: oneDecimal = false
        }
        if oneDecimal {
            return max(value, 0).formatted(.number.precision(.fractionLength(0...1)))
        }
        return count(value).formatted(.number)
    }

    private func count(_ value: Double) -> Int {
        Int(min(max(value.rounded(), 0), 1_000_000_000_000))
    }
}

extension DailyBreakdownContent: Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.day == rhs.day && lhs.summary == rhs.summary
    }
}

fileprivate struct BreakdownRow {
    enum Key: Hashable {
        case nutrient(NutrientKey)
        case water
    }

    enum Unit {
        case grams
        case millilitres
    }

    let key: Key
    let value: Double?
    let target: Double?
    let unit: Unit
    let colourRole: Color?
}

#Preview {
    NavigationStack {
        DailyBreakdownView(day: Day.start(of: .now), activeEnergyKcal: 0)
    }
    .modelContainer(PersistenceController.makeInMemory())
}
