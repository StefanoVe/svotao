import FoodLookup
import NutritionCore
import SwiftUI

extension NutrientDraft {
    init(remote product: RemoteProduct) {
        self.init()
        let n = product.nutrients
        let missing = product.missingFields
        name = product.name
        brand = product.brand ?? ""
        barcode = product.barcode
        basis = product.basis
        kcal = missing.contains(.kcal) ? nil : n.kcal
        kj = n.kj
        fat = missing.contains(.fat) ? nil : n.fat
        saturatedFat = n.saturatedFat
        carbs = missing.contains(.carbs) ? nil : n.carbs
        sugars = n.sugars
        fiber = n.fiber
        protein = missing.contains(.protein) ? nil : n.protein
        salt = n.salt
        servingGrams = product.servingGrams
        highlighted = missing
    }
}

struct LogValuesView: View {
    let nutrients: Nutrients

    @ScaledMetric(relativeTo: .body) private var heroRingSize: CGFloat = 88
    @ScaledMetric(relativeTo: .body) private var tileRingSize: CGFloat = 60
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var kcal: Int { Int(nutrients.kcal.rounded()) }

    private var shares: (protein: Double, carbs: Double, fat: Double) {
        let protein = nutrients.protein * 4
        let carbs = nutrients.carbs * 4
        let fat = nutrients.fat * 9
        let total = protein + carbs + fat
        guard total > 0 else { return (0, 0, 0) }
        return (protein / total, carbs / total, fat / total)
    }

    var body: some View {
        let shares = shares
        VStack(alignment: .leading, spacing: 12) {
            hero
            let protein = LogMacroTile(
                grams: nutrients.protein, name: String(localized: "diary.nutrient.protein", defaultValue: "Proteine"),
                color: Color("RingProtein"), symbol: "dumbbell.fill", share: shares.protein, ringSize: tileRingSize)
            let carbs = LogMacroTile(
                grams: nutrients.carbs, name: String(localized: "diary.nutrient.carbs", defaultValue: "Carboidrati"),
                color: Color("RingCarbs"), symbol: "bolt.fill", share: shares.carbs, ringSize: tileRingSize)
            let fat = LogMacroTile(
                grams: nutrients.fat, name: String(localized: "diary.nutrient.fat", defaultValue: "Grassi"),
                color: Color("RingFat"), symbol: "oval.fill", share: shares.fat, ringSize: tileRingSize)

            if dynamicTypeSize >= .accessibility1 {
                VStack(spacing: 8) {
                    protein
                    carbs
                    fat
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    protein.frame(maxWidth: .infinity)
                    carbs.frame(maxWidth: .infinity)
                    fat.frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("logFood.values")
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(kcal, format: .number)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                Text("kcal")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            GaugeIcon(systemName: "flame.fill", foreground: Color(.systemBackground), background: .primary, size: min(heroRingSize, 120) * 0.6)
        }
    }

    private var accessibilityText: String {
        let protein = nutrients.protein.formatted(.number.precision(.fractionLength(0...1)))
        let carbs = nutrients.carbs.formatted(.number.precision(.fractionLength(0...1)))
        let fat = nutrients.fat.formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "Energia \(kcal) kcal, proteine \(protein) g, carboidrati \(carbs) g, grassi \(fat) g")
    }
}

struct LogMacroTile: View {
    let grams: Double
    let name: String
    let color: Color
    let symbol: String
    let share: Double
    let ringSize: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            Text("\(grams.formatted(.number.precision(.fractionLength(0...1)))) g")
                .font(.title3.bold())
                .monospacedDigit()
            Text(name)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            GaugeRing(progress: share, color: color, lineWidth: 8) {
                GaugeIcon(systemName: symbol, foreground: color, background: Color(.tertiarySystemFill), size: ringSize * 0.38)
            }
            .frame(width: ringSize, height: ringSize)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
