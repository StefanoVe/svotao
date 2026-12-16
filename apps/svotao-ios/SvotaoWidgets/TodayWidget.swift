import SwiftUI
import WidgetKit

/// "Oggi": kcal left as a ring, plus the macros in the medium size. Also on the lock screen.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "today", intent: SvotaoConfigIntent.self, provider: SvotaoProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Oggi")
        .description("Calorie rimaste e macronutrienti di oggi.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SvotaoEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            switch family {
            case .accessoryCircular: circular(snapshot)
            case .accessoryRectangular: rectangular(snapshot)
            case .systemMedium: medium(snapshot)
            default: small(snapshot)
            }
        } else {
            Text("Apri Svotao")
                .font(.caption)
        }
    }

    private func circular(_ snapshot: DaySnapshot) -> some View {
        Gauge(value: kcalProgress(snapshot)) {
            Image(systemName: "flame.fill")
        } currentValueLabel: {
            Text("\(snapshot.kcalLeft ?? 0)")
                .font(.caption2.monospacedDigit())
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private func rectangular(_ snapshot: DaySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(kcalLeftText(snapshot))
                .font(.headline)
            Text("P \(Int(snapshot.protein.rounded())) · C \(Int(snapshot.carbs.rounded())) · G \(Int(snapshot.fat.rounded())) g")
                .font(.caption)
        }
    }

    private func small(_ snapshot: DaySnapshot) -> some View {
        VStack(spacing: 6) {
            ring(snapshot, lineWidth: 8)
                .frame(width: 84, height: 84)
            Text("kcal rimaste")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func medium(_ snapshot: DaySnapshot) -> some View {
        HStack(spacing: 16) {
            ring(snapshot, lineWidth: 10)
                .frame(width: 100, height: 100)
            VStack(alignment: .leading, spacing: 8) {
                Text(kcalLeftText(snapshot))
                    .font(.headline)
                macroRow("Proteine", value: snapshot.protein, target: snapshot.proteinTarget)
                macroRow("Carboidrati", value: snapshot.carbs, target: snapshot.carbsTarget)
                macroRow("Grassi", value: snapshot.fat, target: snapshot.fatTarget)
            }
        }
    }

    private func ring(_ snapshot: DaySnapshot, lineWidth: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: kcalProgress(snapshot))
                .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(snapshot.kcalLeft ?? 0)")
                    .font(.title3.bold().monospacedDigit())
                Text("kcal")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func macroRow(_ name: String, value: Double, target: Int?) -> some View {
        HStack {
            Text(name)
                .font(.caption)
            Spacer()
            Text("\(Int(value.rounded()))\(target.map { " / \($0)" } ?? "") g")
                .font(.caption.monospacedDigit())
        }
    }

    private func kcalLeftText(_ snapshot: DaySnapshot) -> String {
        guard let left = snapshot.kcalLeft else { return "Imposta gli obiettivi" }
        return "\(left) kcal rimaste"
    }
}
