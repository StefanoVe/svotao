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

    private static let periods = [7, 30, 90]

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

    var body: some View {
        List {
            Section("Peso") {
                if weights.isEmpty {
                    Text("Nessuna misura di peso. Registrala con il pulsante in alto.")
                        .foregroundStyle(.secondary)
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
                    .frame(height: 200)
                }
            }

            Section {
                Picker("Periodo", selection: $periodDays) {
                    ForEach(Self.periods, id: \.self) { Text("\($0) giorni").tag($0) }
                }
                .pickerStyle(.segmented)
                Chart {
                    ForEach(points) { point in
                        BarMark(
                            x: .value("Giorno", point.day, unit: .day),
                            y: .value("kcal mangiate", point.eatenKcal))
                        .foregroundStyle(.blue)
                    }
                    ForEach(points.filter { $0.targetKcal != nil }) { point in
                        LineMark(
                            x: .value("Giorno", point.day, unit: .day),
                            y: .value("Obiettivo", point.targetKcal ?? 0),
                            series: .value("Serie", "Obiettivo"))
                        .foregroundStyle(.orange)
                    }
                }
                .frame(height: 220)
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

            // Placeholder: TargetProposalCard is inserted in this section later (adaptive proposal, owned by another agent).
            Section {}
        }
        .navigationTitle("Progressi")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingWeightEntry = true } label: {
                    Label("Registra peso", systemImage: "scalemass")
                }
            }
        }
        .sheet(isPresented: $showingWeightEntry) {
            WeightEntryView()
        }
    }
}
