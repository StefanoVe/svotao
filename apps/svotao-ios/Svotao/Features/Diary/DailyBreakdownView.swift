import NutritionCore
import SwiftData
import SwiftUI

/// The Daily Breakdown (003 US6, T054–T056, R11; FR-025–FR-028). A push from the goal card, inside the
/// Diary's navigation stack. It shows the day's calories (gauge), protein, carbs and fat, water, and the four
/// nutrients the app records only sometimes (saturated fat, sugars, fibre, salt).
///
/// The numbers come from `DaySummary`, built here from the same day-range queries the Diary uses (`DiaryFetch`,
/// R4) and the target set in force on `day`. A nutrient that no entry of the day states shows "—", never "0"
/// (FR-026). Nothing on this screen is a score, grade or good/bad marker (FR-028).
struct DailyBreakdownView: View {
    let day: Date
    /// Active energy of `day`, loaded by `DiaryDayView` and added to the budget, the same value the goal card uses.
    let activeEnergyKcal: Double

    @State private var showingTargets = false
    @Query private var entries: [DiaryEntry]
    @Query private var waterLogs: [WaterLog]
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]
    @ScaledMetric(relativeTo: .largeTitle) private var gaugeDiameter: CGFloat = 200
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    init(day: Date, activeEnergyKcal: Double) {
        self.day = day
        self.activeEnergyKcal = activeEnergyKcal
        _entries = Query(DiaryFetch.entries(on: day))
        _waterLogs = Query(DiaryFetch.water(on: day))
    }

    // MARK: - Derived values

    /// The target set in force on the day, the same rule `DiaryDayContent` uses.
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

    /// Eaten kcal, whole kcal.
    private var eatenKcal: Int { count(summary.kcal.eaten) }

    /// Budget in whole kcal; `nil` without a usable kcal target.
    private var budgetKcal: Int? { summary.kcal.target.map { count($0) } }

    /// The macro rows, in the fixed order protein, carbs, fat (FR-025).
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

    /// Water, the only row with a target besides the macros and kcal (no colour role, FR-028).
    private var waterRow: BreakdownRow {
        BreakdownRow(
            key: .water, value: Double(summary.waterMl),
            target: Double(summary.waterTargetMl), unit: .millilitres, colourRole: nil)
    }

    /// The fraction of the water target drunk, clamped to 0...1; 0 without a usable target.
    private var waterFraction: Double {
        let target = waterRow.target ?? 0
        guard target > 0 else { return 0 }
        return min(max((waterRow.value ?? 0) / target, 0), 1)
    }

    /// The four recorded-only nutrients, in the fixed order saturated fat, sugars, fibre, salt (FR-026).
    /// The value is `nil` when no entry of the day states it, and that row shows "—".
    private var otherRows: [BreakdownRow] {
        [NutrientKey.saturatedFat, .sugars, .fiber, .salt].map { key in
            BreakdownRow(
                key: .nutrient(key),
                value: summary.stated.contains(key) ? summary.totals[key] : nil,
                target: nil, unit: .grams, colourRole: nil)
        }
    }

    /// The text in the centre of the gauge: "eaten / budget", or only the eaten value without a target.
    private var centreValue: String {
        if let budgetKcal {
            return "\(eatenKcal.formatted(.number)) / \(budgetKcal.formatted(.number))"
        }
        return eatenKcal.formatted(.number)
    }

    // MARK: - Body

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

    // MARK: - Cards

    /// A rounded card on the grouped background: 20 pt inside, leading-aligned content.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground)))
    }

    /// Calories and the three macros. The pencil in the top-trailing corner opens the targets.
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

    /// Water: the amount on the left, a small ring with a liquid fill on the right.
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

    /// The other recorded-only values, one row each, with a symbol and no good/bad marker (FR-028).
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

    // MARK: - Gauge

    /// The 270° calorie gauge with its knob, the centre text and the over-target line.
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

    /// The round knob at the end of the progress arc: a ring-coloured disc with a white dot in it.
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

    /// VoiceOver for the gauge: eaten and budget, plus the over-target part when there is one.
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

    // MARK: - Rows

    /// One macro as a full-width capsule with its value, and its name below.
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

    /// The water ring: a short arc of the target reached, with a liquid fill inside the circle.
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

    /// A row of "Altri valori": a symbol, the name, and the value on the right.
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
                // Not stated by any entry of the day (FR-026): an em dash, read as "non indicato".
                Text("—")
                    .accessibilityLabel(Text("non indicato"))
            }
        }
    }

    // MARK: - Names, ids and formatting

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

    /// The decorative symbol of each "Altri valori" row.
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

    /// Grams for the value: salt to 0.1 g, the fibre, sugars and saturated fat to one decimal below 10 g,
    /// and whole grams otherwise (macros included).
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

    /// A non-negative whole number, clamped so an absurd input cannot trap.
    private func count(_ value: Double) -> Int {
        Int(min(max(value.rounded(), 0), 1_000_000_000_000))
    }
}

/// One line of the breakdown, read from `DaySummary` (data-model.md `BreakdownRow`). It has no logic beyond that.
fileprivate struct BreakdownRow {
    enum Key: Hashable {
        case nutrient(NutrientKey)
        case water
    }

    enum Unit {
        case grams
        case millilitres
    }

    /// Which value this row shows.
    let key: Key
    /// `nil` means "—": no entry of the day states this nutrient. Macros and water are never `nil`.
    let value: Double?
    /// The target for the day, or `nil` when there is none (the value is then shown alone).
    let target: Double?
    let unit: Unit
    /// The ring colour of macros; `nil` for the other values, so no colour marks good or bad (FR-028).
    let colourRole: Color?
}

#Preview {
    NavigationStack {
        DailyBreakdownView(day: Day.start(of: .now), activeEnergyKcal: 0)
    }
    .modelContainer(PersistenceController.makeInMemory())
}
