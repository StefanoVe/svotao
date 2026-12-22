import NutritionCore
import SwiftData
import SwiftUI

struct DayHeaderView: View {
    let day: Date
    let eaten: Nutrients
    let target: TargetSet?
    var activeEnergyKcal: Double = 0

    private var budget: Double { Double(target?.kcal ?? 0) + activeEnergyKcal }
    private var remaining: Double { budget - eaten.kcal }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading) {
                    Text("Rimanenti").font(.caption).foregroundStyle(.secondary)
                    Text("\(Int(remaining.rounded())) kcal")
                        .font(.title.bold())
                        .monospacedDigit()
                        .foregroundStyle(remaining < 0 ? .red : .primary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Mangiate").font(.caption).foregroundStyle(.secondary)
                    Text("\(Int(eaten.kcal.rounded())) / \(Int(budget.rounded()))").monospacedDigit()
                }
            }
            if let target {
                MacroBar(name: String(localized: "Proteine"), value: eaten.protein, goal: Double(target.proteinG), color: Color("RingProtein"))
                MacroBar(name: String(localized: "Carboidrati"), value: eaten.carbs, goal: Double(target.carbsG), color: Color("RingCarbs"))
                MacroBar(name: String(localized: "Grassi"), value: eaten.fat, goal: Double(target.fatG), color: Color("RingFat"))
            } else {
                Text("Completa il profilo per vedere gli obiettivi.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct MacroBar: View {
    let name: String
    let value: Double
    let goal: Double
    var color: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).font(.caption)
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(goal)) g").font(.caption).monospacedDigit()
            }
            GlassProgressBar(value: min(value, goal) / max(goal, 1), color: color)
        }
    }
}

struct WaterCard: View {
    let day: Date
    let targetMl: Int
    @Environment(\.modelContext) private var context
    @Query private var logs: [WaterLog]
    @State private var customMl = ""
    @State private var showingCustom = false

    private var totalMl: Int {
        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        return logs.filter { $0.day >= start && $0.day < end }.reduce(0) { $0 + $1.ml }
    }

    var body: some View {
        HStack {
            Image(systemName: "drop.fill").foregroundStyle(.blue)
            VStack(alignment: .leading) {
                Text("Acqua")
                GlassProgressBar(value: Double(min(totalMl, targetMl)) / Double(max(targetMl, 1)))
                Text("\(totalMl) / \(targetMl) ml").font(.caption).monospacedDigit()
            }
            Spacer()
            Button("+250 ml") { add(250) }
                .buttonStyle(.bordered)
            Button { showingCustom = true } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("Quantità personalizzata")
        }
        .alert("Acqua (ml)", isPresented: $showingCustom) {
            TextField("ml", text: $customMl).keyboardType(.numberPad)
            Button("Aggiungi") { if let ml = Int(customMl) { add(ml) }; customMl = "" }
            Button("Annulla", role: .cancel) {}
        }
    }

    private func add(_ ml: Int) {
        try? DiaryRepository(context: context).logWater(ml: ml, day: day, origin: .manual)
    }
}

struct QuantityField: View {
    @Binding var quantity: Double
    @Binding var unit: QuantityUnit
    @Binding var servingLabel: String?
    let servings: [Serving]
    let basis: Basis
    var isRecipe = false
    var numberFont: Font? = nil

    var body: some View {
        HStack {
            TextField("Quantità", value: $quantity, format: .number)
                .keyboardType(.decimalPad)
                .font(numberFont)
            Picker("Unità", selection: $unit) {
                Text(basis == .per100ml ? "ml" : "g").tag(basis == .per100ml ? QuantityUnit.ml : .g)
                if !servings.isEmpty || isRecipe { Text("porzioni").tag(QuantityUnit.serving) }
            }
            .labelsHidden()
        }
        if unit == .serving, !servings.isEmpty {
            Picker("Porzione", selection: Binding(
                get: { servingLabel ?? servings.first?.label ?? "" },
                set: { servingLabel = $0 })
            ) {
                ForEach(servings, id: \.label) { s in
                    Text("\(s.label) (\(Int(s.grams)) \(basis == .per100ml ? "ml" : "g"))").tag(s.label)
                }
            }
        }
    }
}

struct NutrientSummary: View {
    let nutrients: Nutrients

    var body: some View {
        LabeledContent("Energia", value: "\(Int(nutrients.kcal.rounded())) kcal")
        LabeledContent("Proteine", value: grams(nutrients.protein))
        LabeledContent("Carboidrati", value: grams(nutrients.carbs))
        LabeledContent("Grassi", value: grams(nutrients.fat))
    }

    private func grams(_ v: Double) -> String {
        "\(v.formatted(.number.precision(.fractionLength(0...1)))) g"
    }
}
