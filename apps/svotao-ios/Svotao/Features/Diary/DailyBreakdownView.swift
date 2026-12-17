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

    @Query private var entries: [DiaryEntry]
    @Query private var waterLogs: [WaterLog]
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]
    @ScaledMetric(relativeTo: .largeTitle) private var gaugeDiameter: CGFloat = 160
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    // MARK: - Body

    var body: some View {
        List {
            gaugeSection

            Section {
                ForEach(macroRows, id: \.key) { row in
                    breakdownRow(row)
                }
            } header: {
                Text("Macronutrienti")
            }

            // The water row is labelled like the other rows (L6). Its VoiceOver sentence stays on the value.
            if waterEnabled {
                Section {
                    LabeledContent {
                        waterValue(waterRow)
                    } label: {
                        Text(String(localized: "diary.water.title", defaultValue: "Acqua"))
                            .accessibilityHidden(true)
                    }
                }
            }

            Section {
                ForEach(otherRows, id: \.key) { row in
                    breakdownRow(row)
                }
            } header: {
                Text("Altri valori")
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityIdentifier("breakdown.screen")
        .navigationTitle(String(localized: "Dettaglio del giorno"))
        .navigationSubtitle(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    TargetsView()
                } label: {
                    Label(
                        String(localized: "Modifica obiettivi"),
                        systemImage: SvotaoAction.edit.systemImage ?? "pencil")
                        .labelStyle(AdaptiveLabelStyle())
                }
                .accessibilityIdentifier("breakdown.editTargets")
            }
        }
    }

    // MARK: - Gauge

    private var gaugeSection: some View {
        Section {
            VStack(spacing: 12) {
                // M3: at accessibility sizes the "di N kcal" line moves below the ring, and the ring is capped at
                // 240 pt, so no label overflows the ring.
                let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
                ZStack {
                    ProgressRing(
                        progress: summary.kcal.ringProgress,
                        color: Color("RingEnergy"),
                        lineWidth: 12)
                    VStack(spacing: 2) {
                        Text(eatenKcal, format: .number)
                            .font(.largeTitle)
                            .monospacedDigit()
                        if let budgetKcal, !isAccessibilitySize {
                            Text("di \(budgetKcal.formatted(.number)) kcal")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                .frame(
                    width: isAccessibilitySize ? min(gaugeDiameter, 240) : gaugeDiameter,
                    height: isAccessibilitySize ? min(gaugeDiameter, 240) : gaugeDiameter)

                if isAccessibilitySize, let budgetKcal {
                    Text("di \(budgetKcal.formatted(.number)) kcal")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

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

    /// A `LabeledContent` row: the name on the left, the value on the right. The colour dot is decorative.
    private func breakdownRow(_ row: BreakdownRow) -> some View {
        LabeledContent {
            valueView(for: row)
        } label: {
            HStack(spacing: 8) {
                if let colour = row.colourRole {
                    Circle()
                        .fill(colour)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                }
                Text(name(for: row.key))
            }
        }
        .accessibilityIdentifier(identifier(for: row.key))
    }

    /// The water value in the labelled "Acqua" row, with the VoiceOver sentence from the contract.
    private func waterValue(_ row: BreakdownRow) -> some View {
        valueView(for: row)
            .accessibilityLabel(
                Text("Acqua, \(count(row.value ?? 0)) su \(count(row.target ?? 0)) millilitri"))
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
