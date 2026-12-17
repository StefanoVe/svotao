import Charts
import NutritionCore
import SwiftData
import SwiftUI

/// Progress tab (T036, US2-3): weight trend, daily kcal against the target, and the average intake.
struct ProgressScreen: View {
    @Query(sort: \WeightLog.measuredAt) private var weights: [WeightLog]
    @Query private var entries: [DiaryEntry]
    @Query(sort: \TargetSet.effectiveFrom) private var targets: [TargetSet]
    @State private var periodDays = 7
    @State private var showingWeightEntry = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let periods = [7, 30, 90]

    /// Accessibility text sizes get a taller chart, fewer x-axis labels and the target as a text line.
    private var isAccessibilitySize: Bool { dynamicTypeSize >= .accessibility1 }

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
        guard let first = weights.first, let last = weights.last else {
            return String(localized: "Nessuna misura di peso.")
        }
        return String(localized: "Da \(String(format: "%.1f", first.kg)) kg a \(String(format: "%.1f", last.kg)) kg in \(weights.count) misure.")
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
        List {
            Section("Peso") {
                if weights.isEmpty {
                    ContentUnavailableView {
                        Label("Nessun peso registrato", systemImage: "scalemass")
                    } description: {
                        Text("Il grafico compare dopo la prima misura.")
                    } actions: {
                        Button("Registra peso") { showingWeightEntry = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if weights.count == 1, let only = weights.first {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(only.kg.formatted(.number.precision(.fractionLength(1)))) kg")
                            .font(.title2)
                            .monospacedDigit()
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
                    Chart {
                        ForEach(weights) { weight in
                            LineMark(
                                x: .value("Giorno", weight.measuredAt),
                                y: .value("Peso (kg)", weight.kg))
                            PointMark(
                                x: .value("Giorno", weight.measuredAt),
                                y: .value("Peso (kg)", weight.kg))
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxis {
                        AxisMarks(position: .leading)
                    }
                    .frame(height: 200)
                    .accessibilityChartDescriptor(WeightChartAccessibility(
                        labels: weights.map { $0.measuredAt.formatted(date: .abbreviated, time: .omitted) },
                        kg: weights.map(\.kg),
                        summary: weightSummary))
                }
            }

            Section {
                Picker("Periodo", selection: $periodDays) {
                    ForEach(Self.periods, id: \.self) { Text("\($0) giorni").tag($0) }
                }
                .pickerStyle(.segmented)
                if isAccessibilitySize, let currentTarget {
                    Text("Obiettivo: \(currentTarget.formatted()) kcal")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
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
                if let average {
                    LabeledContent("Media giornaliera") {
                        Text("\(Int(average.kcal.rounded())) kcal").monospacedDigit()
                    }
                }
            } header: {
                Text("Calorie al giorno")
            } footer: {
                if let average {
                    Text("Media sui \(average.days) giorni con voci nel periodo di \(periodDays) giorni.")
                } else {
                    Text("Nessuna voce nel periodo selezionato.")
                }
            }

            TargetProposalCard()
        }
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
