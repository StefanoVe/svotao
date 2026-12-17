import Charts
import NutritionCore
import SwiftData
import SwiftUI

/// Progress tab (T036, US2-3): weight trend with BMI, daily kcal against the target, and the average intake.
struct ProgressScreen: View {
    @Query(sort: \WeightLog.measuredAt) private var weights: [WeightLog]
    @Query private var profiles: [Profile]
    @Query private var entries: [DiaryEntry]
    @Query(sort: \TargetSet.effectiveFrom) private var targets: [TargetSet]
    @State private var periodDays = 7
    @State private var weightPeriod: WeightPeriod = .month
    @State private var selectedWeightDate: Date?
    @State private var showingWeightEntry = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let periods = [7, 30, 90]

    /// Accessibility text sizes get a taller chart, fewer x-axis labels and the target as a text line.
    private var isAccessibilitySize: Bool { dynamicTypeSize >= .accessibility1 }

    /// Weights inside the chosen weight period (all of them for `.all`), oldest first.
    private var filteredWeights: [WeightLog] {
        guard let days = weightPeriod.days else { return weights }
        let cutoff = Day.adding(-days, to: Day.today())
        return weights.filter { $0.measuredAt >= cutoff }
    }

    /// Weight nearest to the selected date, or the latest one when nothing is selected.
    private var activeWeight: WeightLog? {
        let list = filteredWeights
        guard let selected = selectedWeightDate else { return list.last }
        return list.min { abs($0.measuredAt.timeIntervalSince(selected)) < abs($1.measuredAt.timeIntervalSince(selected)) }
    }

    /// Change over the chosen period, shown only with at least two weights.
    private var weightChangeText: String? {
        guard filteredWeights.count >= 2, let first = filteredWeights.first, let last = filteredWeights.last else {
            return nil
        }
        let delta = last.kg - first.kg
        let sign = delta < 0 ? "−" : "+"
        return "\(sign)\(abs(delta).formatted(.number.precision(.fractionLength(1)))) kg"
    }

    /// BMI from the latest weight and the profile height; nil without a profile or a weight.
    private var bmiValue: Double? {
        guard let profile = profiles.first, let latest = weights.last, profile.heightCm > 0 else { return nil }
        let meters = profile.heightCm / 100
        return latest.kg / (meters * meters)
    }

    /// Target in force on the last day of the period.
    private var currentTarget: Int? {
        points.last(where: { $0.targetKcal != nil })?.targetKcal
    }

    /// One calendar day of the selected period.
    private struct DayPoint: Identifiable {
        let day: Date
        let eatenKcal: Double
        let targetKcal: Int?
        let hasEntries: Bool
        var id: Date { day }
    }

    /// The period ends today and runs back `periodDays` days, oldest first.
    private var points: [DayPoint] {
        let today = Day.today()
        return (0..<periodDays).reversed().map { offset in
            let day = Day.adding(-offset, to: today)
            let end = Day.adding(1, to: day)
            let dayEntries = entries.filter { $0.day >= day && $0.day < end }
            return DayPoint(
                day: day,
                eatenKcal: dayEntries.reduce(0) { $0 + $1.nutrientsSnapshot.kcal },
                targetKcal: targetKcal(on: day),
                hasEntries: !dayEntries.isEmpty)
        }
    }

    /// Target in force on `day`: the latest TargetSet with `effectiveFrom <= day`.
    private func targetKcal(on day: Date) -> Int? {
        targets.last { $0.effectiveFrom <= day }?.kcal
    }

    /// Average over the days that have entries, so unlogged days do not pull it down.
    private var average: (kcal: Double, days: Int)? {
        let logged = points.filter(\.hasEntries)
        guard !logged.isEmpty else { return nil }
        let total = logged.reduce(0) { $0 + $1.eatenKcal }
        return (total / Double(logged.count), logged.count)
    }

    /// Short text for VoiceOver: first and last weight of the trend.
    private var weightSummary: String {
        guard let first = filteredWeights.first, let last = filteredWeights.last else {
            return String(localized: "Nessuna misura di peso.")
        }
        return String(localized: "Da \(String(format: "%.1f", first.kg)) kg a \(String(format: "%.1f", last.kg)) kg in \(filteredWeights.count) misure.")
    }

    /// Short text for VoiceOver: the average kcal over the logged days and the target.
    private var kcalSummary: String {
        let target = points.last(where: { $0.targetKcal != nil })?.targetKcal
        guard let average else {
            return String(localized: "Nessuna voce nel periodo selezionato.")
        }
        let averageText = "\(Int(average.kcal.rounded()))"
        if let target {
            return String(localized: "Media \(averageText) kcal su \(average.days) giorni, obiettivo \(target) kcal.")
        }
        return String(localized: "Media \(averageText) kcal su \(average.days) giorni.")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                weightCard
                if let bmi = bmiValue {
                    bmiCard(bmi)
                }
                kcalCard
                TargetProposalCard()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .onChange(of: weightPeriod) { _, _ in selectedWeightDate = nil }
        .navigationTitle("Progressi")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SvotaoButton(.logWeight) { showingWeightEntry = true }
            }
        }
        .sheet(isPresented: $showingWeightEntry) {
            WeightEntryView()
        }
    }

    // MARK: - Cards

    /// Rounded grouped card that wraps its content.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground)))
    }

    // MARK: - Weight

    private var weightCard: some View {
        card {
            if weights.isEmpty {
                ContentUnavailableView {
                    Label("Nessun peso registrato", systemImage: "scalemass")
                } description: {
                    Text("Il grafico compare dopo la prima misura.")
                } actions: {
                    Button("Registra peso") { showingWeightEntry = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                weightHeader
                weightBody
            }
        }
    }

    private var weightHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Peso")
                    .font(.title3.bold())
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let latest = weights.last {
                        Text("\(latest.kg.formatted(.number.precision(.fractionLength(1)))) kg")
                            .font(.title.bold())
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if let change = weightChangeText {
                        Text(change)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 0)
            weightPeriodMenu
        }
    }

    private var weightPeriodMenu: some View {
        Menu {
            Picker("Periodo del peso", selection: $weightPeriod) {
                ForEach(WeightPeriod.allCases) { period in
                    Text(period.title).tag(period)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(weightPeriod.title)
                Image(systemName: "chevron.down")
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
        }
    }

    @ViewBuilder
    private var weightBody: some View {
        if filteredWeights.isEmpty {
            Text("Nessuna misura nel periodo selezionato.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if filteredWeights.count == 1, let only = filteredWeights.first {
            VStack(alignment: .leading, spacing: 4) {
                Text(only.measuredAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Aggiungi un'altra misura per vedere l'andamento.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            weightChart
        }
    }

    private var weightChart: some View {
        let kgs = filteredWeights.map(\.kg)
        let yMin = ((kgs.min() ?? 0) - 1).rounded(.down)
        let yMax = ((kgs.max() ?? 0) + 1).rounded(.up)
        let active = activeWeight
        let xFormat: Date.FormatStyle = weightPeriod == .week
            ? .dateTime.weekday(.abbreviated)
            : .dateTime.day().month(.abbreviated)
        return Chart {
            ForEach(filteredWeights) { weight in
                AreaMark(
                    x: .value("Giorno", weight.measuredAt),
                    yStart: .value("Base", yMin),
                    yEnd: .value("Peso (kg)", weight.kg))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(
                    colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .bottom))
            }
            ForEach(filteredWeights) { weight in
                LineMark(
                    x: .value("Giorno", weight.measuredAt),
                    y: .value("Peso (kg)", weight.kg))
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 3))
                .foregroundStyle(Color.accentColor)
            }
            ForEach(filteredWeights) { weight in
                PointMark(
                    x: .value("Giorno", weight.measuredAt),
                    y: .value("Peso (kg)", weight.kg))
                .symbol { weightDot }
                .annotation(position: .top, spacing: 8) {
                    if weight.id == active?.id {
                        weightBubble(weight)
                    }
                }
            }
        }
        .chartYScale(domain: yMin...yMax)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                AxisValueLabel {
                    if let kg = value.as(Double.self) {
                        Text(String(format: "%.0f kg", kg))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: isAccessibilitySize ? 3 : 5)) { _ in
                AxisValueLabel(format: xFormat)
            }
        }
        .chartXSelection(value: $selectedWeightDate)
        .frame(height: 200)
        .accessibilityChartDescriptor(WeightChartAccessibility(
            labels: filteredWeights.map { $0.measuredAt.formatted(date: .abbreviated, time: .omitted) },
            kg: filteredWeights.map(\.kg),
            summary: weightSummary))
    }

    /// Small white point with an accent border.
    private var weightDot: some View {
        Circle()
            .strokeBorder(Color.accentColor, lineWidth: 2)
            .background(Circle().fill(Color.white))
            .frame(width: 10, height: 10)
    }

    private func weightBubble(_ weight: WeightLog) -> some View {
        Text("\(weight.kg.formatted(.number.precision(.fractionLength(1)))) kg")
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.accentColor))
    }

    // MARK: - BMI

    private func bmiCard(_ bmi: Double) -> some View {
        let category = BMICategory(bmi: bmi)
        let bmiText = bmi.formatted(.number.precision(.fractionLength(1)))
        return card {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Il tuo BMI")
                            .font(.title3.bold())
                        Text("(Indice di massa corporea)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(bmiText)
                            .font(.largeTitle.bold())
                            .monospacedDigit()
                        Text("Il tuo peso è")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(category.title)
                            .font(.subheadline)
                            .foregroundStyle(category.color)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(category.color.opacity(0.15)))
                    }
                    bmiBar(bmi)
                    bmiLegend
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("BMI \(bmiText), \(category.title)")
                .accessibilityIdentifier("progress.bmi")

                Text("Il BMI è un'indicazione generale e non tiene conto della composizione corporea.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Gradient scale from BMI 15 to 40 with a marker at the clamped value.
    private func bmiBar(_ bmi: Double) -> some View {
        let fraction = CGFloat((min(max(bmi, 15), 40) - 15) / 25)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(
                        colors: [.blue, .teal, .green, .yellow, .orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing))
                    .frame(height: 10)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.accentColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 2))
                    .frame(width: 8, height: 22)
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    .offset(x: proxy.size.width * fraction - 4)
            }
        }
        .frame(height: 22)
    }

    private var bmiLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ForEach(BMICategory.allCases) { category in
                    legendItem(category)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    legendItem(.under)
                    legendItem(.normal)
                }
                GridRow {
                    legendItem(.over)
                    legendItem(.obese)
                }
            }
        }
    }

    private func legendItem(_ category: BMICategory) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(category.color)
                .frame(width: 8, height: 8)
            Text(category.title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Kcal

    private var kcalCard: some View {
        card {
            Text("Calorie al giorno")
                .font(.title3.bold())
            Picker("Periodo", selection: $periodDays) {
                ForEach(Self.periods, id: \.self) { Text("\($0) giorni").tag($0) }
            }
            .pickerStyle(.segmented)
            if isAccessibilitySize, let currentTarget {
                Text("Obiettivo: \(currentTarget.formatted()) kcal")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            kcalChart
            if let average {
                LabeledContent("Media giornaliera") {
                    Text("\(Int(average.kcal.rounded())) kcal").monospacedDigit()
                }
            }
            Text(kcalFooter)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var kcalFooter: String {
        if let average {
            return String(localized: "Media sui \(average.days) giorni con voci nel periodo di \(periodDays) giorni.")
        }
        return String(localized: "Nessuna voce nel periodo selezionato.")
    }

    private var kcalChart: some View {
        Chart {
            ForEach(points) { point in
                BarMark(
                    x: .value("Giorno", point.day, unit: .day),
                    y: .value("kcal mangiate", point.eatenKcal))
                .foregroundStyle(Color("RingEnergy"))
            }
            ForEach(points.filter { $0.targetKcal != nil }) { point in
                LineMark(
                    x: .value("Giorno", point.day, unit: .day),
                    y: .value("Obiettivo", point.targetKcal ?? 0),
                    series: .value("Serie", "Obiettivo"))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                .annotation(
                    position: .top,
                    alignment: .trailing,
                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                ) {
                    if !isAccessibilitySize,
                        point.id == points.last(where: { $0.targetKcal != nil })?.id,
                        let target = point.targetKcal {
                        Text("Obiettivo \(target.formatted())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            if isAccessibilitySize {
                AxisMarks(values: .stride(by: .day, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day())
                }
            } else {
                AxisMarks()
            }
        }
        .frame(height: isAccessibilitySize ? 320 : 220)
        .accessibilityChartDescriptor(KcalChartAccessibility(
            labels: points.map { $0.day.formatted(.dateTime.day().month(.abbreviated)) },
            eatenKcal: points.map(\.eatenKcal),
            targetKcal: points.map { $0.targetKcal.map(Double.init) },
            summary: kcalSummary))
    }
}

/// Weight period chosen from the capsule menu in the weight card.
private enum WeightPeriod: String, CaseIterable, Identifiable {
    case week, month, quarter, all

    var id: Self { self }

    var title: String {
        switch self {
        case .week: return "Settimana"
        case .month: return "Mese"
        case .quarter: return "3 mesi"
        case .all: return "Tutto"
        }
    }

    /// Length of the period in days; nil for all measurements.
    var days: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        case .all: return nil
        }
    }
}

/// WHO BMI categories with their colour.
private enum BMICategory: CaseIterable, Identifiable {
    case under, normal, over, obese

    var id: Self { self }

    init(bmi: Double) {
        switch bmi {
        case ..<18.5: self = .under
        case ..<25: self = .normal
        case ..<30: self = .over
        default: self = .obese
        }
    }

    var title: String {
        switch self {
        case .under: return "Sottopeso"
        case .normal: return "Normopeso"
        case .over: return "Sovrappeso"
        case .obese: return "Obesità"
        }
    }

    var color: Color {
        switch self {
        case .under: return .blue
        case .normal: return .green
        case .over: return .orange
        case .obese: return .red
        }
    }
}

/// VoiceOver description of the weight trend (A-01).
struct WeightChartAccessibility: AXChartDescriptorRepresentable {
    let labels: [String]
    let kg: [Double]
    let summary: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let lower = (kg.min() ?? 0).rounded(.down)
        let upper = max((kg.max() ?? 0).rounded(.up), lower + 1)
        let xAxis = AXCategoricalDataAxisDescriptor(title: "Giorno", categoryOrder: labels)
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Peso (kg)",
            range: lower...upper,
            gridlinePositions: []
        ) { value in
            String(format: "%.1f kg", value)
        }
        let series = AXDataSeriesDescriptor(
            name: "Peso",
            isContinuous: false,
            dataPoints: zip(labels, kg).map { AXDataPoint(x: $0.0, y: $0.1) })
        return AXChartDescriptor(
            title: "Andamento del peso",
            summary: summary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series])
    }
}

/// VoiceOver description of the daily kcal chart against the target (A-01).
struct KcalChartAccessibility: AXChartDescriptorRepresentable {
    let labels: [String]
    let eatenKcal: [Double]
    let targetKcal: [Double?]
    let summary: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let maximum = max(eatenKcal.max() ?? 0, targetKcal.compactMap { $0 }.max() ?? 0, 1)
        let xAxis = AXCategoricalDataAxisDescriptor(title: "Giorno", categoryOrder: labels)
        let yAxis = AXNumericDataAxisDescriptor(
            title: "kcal",
            range: 0...maximum,
            gridlinePositions: []
        ) { value in
            "\(Int(value.rounded())) kcal"
        }
        let eaten = AXDataSeriesDescriptor(
            name: "kcal mangiate",
            isContinuous: false,
            dataPoints: zip(labels, eatenKcal).map { AXDataPoint(x: $0.0, y: $0.1) })
        let target = AXDataSeriesDescriptor(
            name: "Obiettivo",
            isContinuous: false,
            dataPoints: zip(labels, targetKcal).compactMap { label, value in
                value.map { AXDataPoint(x: label, y: $0) }
            })
        return AXChartDescriptor(
            title: "Calorie al giorno",
            summary: summary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [eaten, target])
    }
}
