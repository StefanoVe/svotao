import NutritionCore
import SwiftData
import SwiftUI

/// Logs a recipe by servings or by grams (T059, FR-014). The entry is stored with `DiaryRepository.log(recipe:...)`.
struct RecipeLogView: View {
    let recipe: Recipe
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var byServing = true
    @State private var quantity: Double = 1
    @State private var error: String?

    private var unit: QuantityUnit { byServing ? .serving : .g }

    /// Grams of one serving: the cooked weight when known, otherwise the ingredients' total.
    private var gramsPerServing: Double {
        let total = recipe.cookedWeightG ?? recipe.ingredients.reduce(0) { $0 + $1.grams }
        return total / Double(max(recipe.servings, 1))
    }

    private var preview: Nutrients? {
        DiaryRepository.snapshot(
            food: nil, recipe: recipe, quantity: quantity, unit: unit, servingLabel: nil)
    }

    var body: some View {
        Form {
            Section(recipe.name) {
                Picker("Misura", selection: $byServing) {
                    Text("Porzioni").tag(true)
                    Text("Grammi").tag(false)
                }
                .pickerStyle(.segmented)
                .onChange(of: byServing) { _, servingMode in
                    quantity = servingMode ? 1 : gramsPerServing
                }
                TextField(byServing ? "Porzioni" : "Grammi", value: $quantity, format: .number)
                    .keyboardType(.decimalPad)
                LabeledContent("Pasto", value: slot.localizedName)
            }
            if let preview {
                Section("Valori") { NutrientSummary(nutrients: preview) }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Registra")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Registra") { log() }.disabled(quantity <= 0)
            }
        }
    }

    private func log() {
        do {
            try DiaryRepository(context: context).log(
                recipe: recipe, quantity: quantity, unit: unit, slot: slot, day: day, origin: .manual)
            onDone()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
