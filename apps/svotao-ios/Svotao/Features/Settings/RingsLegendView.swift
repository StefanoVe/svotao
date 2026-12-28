import SwiftUI

struct RingsLegendView: View {
    var body: some View {
        List {
            Section {
                RingsLegendDrawing()
                    .padding(.vertical, 8)
            }
            Section {
                SettingsRow("Calorie", detail: String(localized: "Primo anello"), systemImage: "flame.fill", tint: .primary)
                ForEach(MacroTarget.allCases, id: \.self) { macro in
                    SettingsRow(
                        LocalizedStringKey(macro.localizedName),
                        detail: macroDetail(macro),
                        systemImage: macro.symbol,
                        tint: macro.color)
                }
            } header: {
                Text("Dall'esterno all'interno")
            }
            Section {
                Text("Il numero in basso indica le calorie rimaste. Con il + indica quelle oltre l'obiettivo.")
                    .font(.subheadline)
                Text("Un anello pieno indica che hai raggiunto l'obiettivo.")
                    .font(.subheadline)
                Text("Una riga dentro l'anello indica quanto lo hai superato.")
                    .font(.subheadline)
                Text("Un anello vuoto indica che non hai registrato nulla o che manca l'obiettivo.")
                    .font(.subheadline)
                Text("Nella schermata di blocco gli anelli hanno un solo colore.")
                    .font(.subheadline)
            } header: {
                Text("Come leggerli")
            }
        }
        .diaryScreenStyle()
        .navigationTitle("Anelli del widget")
    }

    private func macroDetail(_ macro: MacroTarget) -> String {
        switch macro {
        case .protein: String(localized: "Secondo anello")
        case .carbs: String(localized: "Terzo anello")
        case .fat: String(localized: "Quarto anello")
        }
    }
}

private struct RingsLegendDrawing: View {
    @ScaledMetric(relativeTo: .body) private var baseSize: CGFloat = 140

    private var size: CGFloat { min(baseSize, 200) }
    private var lineWidth: CGFloat { size * 0.08 }
    private var step: CGFloat { lineWidth + size * 0.03 }

    private var rings: [(fraction: Double, color: Color)] {
        [
            (0.5, .primary),
            (0.25, MacroTarget.protein.color),
            (0.75, MacroTarget.carbs.color),
            (1, MacroTarget.fat.color),
        ]
    }

    var body: some View {
        ZStack {
            ForEach(rings.indices, id: \.self) { index in
                LegendRing(
                    fraction: rings[index].fraction,
                    color: rings[index].color,
                    diameter: size - lineWidth - CGFloat(index) * 2 * step,
                    lineWidth: lineWidth)
            }
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

private struct LegendRing: View {
    let fraction: Double
    let color: Color
    let diameter: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: diameter, height: diameter)
    }
}
