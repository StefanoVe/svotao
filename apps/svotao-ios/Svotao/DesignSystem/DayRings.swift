import SwiftUI

/// Values behind the day header rings (R8). Amounts are in kcal for the calorie ring and grams for macros.
struct DayRingsModel: Equatable, Sendable {
    struct Macro: Equatable, Sendable {
        var eaten: Double
        var target: Double

        var progress: Double {
            guard target > 0 else { return 0 }
            return max(eaten, 0) / target
        }
    }

    var kcalEaten: Double
    var kcalTarget: Double
    var protein: Macro
    var carbs: Macro
    var fat: Macro

    init(kcalEaten: Double, kcalTarget: Double, protein: Macro, carbs: Macro, fat: Macro) {
        self.kcalEaten = kcalEaten
        self.kcalTarget = kcalTarget
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    var kcalProgress: Double {
        guard kcalTarget > 0 else { return 0 }
        return max(kcalEaten, 0) / kcalTarget
    }

    /// Kcal still available. Negative when over the budget.
    var kcalRemaining: Double { kcalTarget - kcalEaten }
}

/// The day header rings: one calorie ring with the remaining kcal in its centre, and three macro rings.
/// A ring over 100% draws a second, darker lap on top of the full ring (R8).
struct DayRings: View {
    let model: DayRingsModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var calorieDiameter: CGFloat = 120
    @ScaledMetric(relativeTo: .body) private var macroDiameter: CGFloat = 44

    private var calorieLineWidth: CGFloat { 12 }
    private var macroLineWidth: CGFloat { 5 }

    var body: some View {
        Group {
            if dynamicTypeSize >= .accessibility1 {
                stackedLayout
            } else {
                ViewThatFits(in: .horizontal) {
                    horizontalLayout
                    stackedLayout
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: model)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: - Layouts

    /// Big ring on the left, macro rings on the right.
    private var horizontalLayout: some View {
        HStack(alignment: .center, spacing: 20) {
            calorieRing
            HStack(alignment: .top, spacing: 16) {
                macroRings
            }
        }
        .padding(.vertical, 8)
    }

    /// Calorie ring above, macro rings below. Used at accessibility sizes.
    private var stackedLayout: some View {
        VStack(alignment: .center, spacing: 20) {
            calorieRing
            HStack(alignment: .top, spacing: 24) {
                macroRings
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Rings

    private var calorieRing: some View {
        ZStack {
            Ring(progress: model.kcalProgress, color: Color("RingEnergy"), lineWidth: calorieLineWidth)
                .frame(width: calorieDiameter, height: calorieDiameter)
            calorieCentre
        }
        .frame(width: calorieDiameter, height: calorieDiameter)
    }

    @ViewBuilder
    private var calorieCentre: some View {
        if model.kcalRemaining >= 0 {
            VStack(spacing: 2) {
                Text(Int(model.kcalRemaining.rounded()), format: .number)
                    .font(.title.weight(.bold))
                    .monospacedDigit()
                Text("kcal rimaste")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
        } else {
            VStack(spacing: 2) {
                Label {
                    Text("+\(Int((-model.kcalRemaining).rounded(.up))) kcal")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Color("Warning"))
                }
                .fixedSize(horizontal: false, vertical: true)
                Text("oltre l'obiettivo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var macroRings: some View {
        macroRing(name: "Proteine", macro: model.protein, color: Color("RingProtein"))
        macroRing(name: "Carboidrati", macro: model.carbs, color: Color("RingCarbs"))
        macroRing(name: "Grassi", macro: model.fat, color: Color("RingFat"))
    }

    private func macroRing(name: String, macro: DayRingsModel.Macro, color: Color) -> some View {
        VStack(spacing: 6) {
            Ring(progress: macro.progress, color: color, lineWidth: macroLineWidth)
                .frame(width: macroDiameter, height: macroDiameter)
            Text(name)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(Int(max(macro.eaten, 0).rounded())) / \(Int(macro.target.rounded())) g")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
    }

    // MARK: - Accessibility

    private var accessibilitySummary: String {
        let kcalEaten = Int(model.kcalEaten.rounded())
        let kcalTarget = Int(model.kcalTarget.rounded())
        let calorie: String
        if model.kcalRemaining >= 0 {
            calorie = "Calorie: \(kcalEaten) su \(kcalTarget), rimangono \(Int(model.kcalRemaining.rounded()))."
        } else {
            calorie = "Calorie: \(kcalEaten) su \(kcalTarget), oltre di \(Int((-model.kcalRemaining).rounded(.up)))."
        }
        return [
            calorie,
            macroSummary(name: "Proteine", macro: model.protein),
            macroSummary(name: "Carboidrati", macro: model.carbs),
            macroSummary(name: "Grassi", macro: model.fat)
        ]
        .joined(separator: " ")
    }

    private func macroSummary(name: String, macro: DayRingsModel.Macro) -> String {
        "\(name) \(Int(max(macro.eaten, 0).rounded())) su \(Int(macro.target.rounded())) grammi."
    }
}

/// A ring: a faint full track, the progress arc with round caps, and, above 100%, a darker second lap.
private struct Ring: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.2), lineWidth: lineWidth)

            if progress > 0 {
                Circle()
                    .trim(from: 0, to: min(progress, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }

            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .brightness(-0.15)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, x: 0, y: 1)
            }
        }
    }
}

#Preview("Sotto l'obiettivo") {
    DayRings(model: DayRingsModel(
        kcalEaten: 1200,
        kcalTarget: 2000,
        protein: .init(eaten: 60, target: 120),
        carbs: .init(eaten: 150, target: 250),
        fat: .init(eaten: 30, target: 70)
    ))
    .padding()
}

#Preview("All'obiettivo") {
    DayRings(model: DayRingsModel(
        kcalEaten: 2000,
        kcalTarget: 2000,
        protein: .init(eaten: 120, target: 120),
        carbs: .init(eaten: 250, target: 250),
        fat: .init(eaten: 70, target: 70)
    ))
    .padding()
}

#Preview("Oltre l'obiettivo") {
    DayRings(model: DayRingsModel(
        kcalEaten: 2350,
        kcalTarget: 2000,
        protein: .init(eaten: 140, target: 120),
        carbs: .init(eaten: 280, target: 250),
        fat: .init(eaten: 85, target: 70)
    ))
    .padding()
}

#Preview("Testo grande") {
    DayRings(model: DayRingsModel(
        kcalEaten: 1200,
        kcalTarget: 2000,
        protein: .init(eaten: 60, target: 120),
        carbs: .init(eaten: 150, target: 250),
        fat: .init(eaten: 30, target: 70)
    ))
    .padding()
    .environment(\.dynamicTypeSize, .accessibility3)
}
