import NutritionCore
import SwiftData
import SwiftUI

/// Creates or edits a recipe: name (required), ingredients from the library with grams,
/// servings (≥ 1) and an optional cooked weight (T059, data-model.md `Recipe`).
struct RecipeEditorView: View {
    let recipe: Recipe?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private struct IngredientDraft: Identifiable {
        let id = UUID()
        let food: Food
        var grams: Double
    }

    @State private var name: String
    @State private var servings: Int
    @State private var cookedText: String
    @State private var drafts: [IngredientDraft]
    @State private var addingIngredient = false
    @State private var feedback: InlineFeedback?

    init(recipe: Recipe?) {
        self.recipe = recipe
        _name = State(initialValue: recipe?.name ?? "")
        _servings = State(initialValue: recipe?.servings ?? 1)
        _cookedText = State(initialValue: recipe?.cookedWeightG.map { String(Int($0.rounded())) } ?? "")
        _drafts = State(initialValue: recipe?.ingredients.compactMap { ingredient in
            ingredient.food.map { IngredientDraft(food: $0, grams: ingredient.grams) }
        } ?? [])
    }

    /// Cooked weight: `nil` when empty; `nil` also when it does not parse (then it is rejected by `isValid`).
    private var cookedWeight: Double? { parseNumber(cookedText) }

    private var cookedValid: Bool {
        cookedText.trimmingCharacters(in: .whitespaces).isEmpty || (cookedWeight ?? 0) > 0
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !drafts.isEmpty
            && drafts.allSatisfy { $0.grams > 0 }
            && servings >= 1
            && cookedValid
    }

    private var previewPerServing: Nutrients {
        let values = drafts.map { RecipeIngredientValue(nutrientsPer100: $0.food.nutrients, grams: $0.grams) }
        return RecipeMath.perServing(values, servings: servings)
    }

    var body: some View {
        Form {
            Section("Ricetta") {
                TextField("Nome", text: $name)
                Stepper("Porzioni: \(servings)", value: $servings, in: 1...99)
                TextField("Peso cotto in g (facoltativo)", text: $cookedText)
                    .keyboardType(.decimalPad)
                FieldError(cookedValid ? nil : "Inserisci un peso maggiore di zero.")
            }
            Section {
                ForEach($drafts) { $draft in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(draft.food.name)
                            Spacer()
                            TextField("g", value: $draft.grams, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(minWidth: 60, maxWidth: 140)
                        }
                        FieldError(draft.grams > 0 ? nil : "Inserisci un valore maggiore di zero.")
                    }
                }
                .onDelete { drafts.remove(atOffsets: $0) }
                Button { addingIngredient = true } label: {
                    Label(SvotaoAction.add)
                }
            } header: {
                Text("Ingredienti")
            } footer: {
                Text("Almeno un ingrediente con grammi maggiori di zero.")
            }
            if !drafts.isEmpty {
                Section("Per porzione") { NutrientSummary(nutrients: previewPerServing) }
            }
        }
        .navigationTitle(recipe == nil ? "Nuova ricetta" : "Modifica ricetta")
        .navigationBarTitleDisplayMode(.inline)
        .inlineFeedback($feedback)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Salva") { save() }.disabled(!isValid)
            }
        }
        .sheet(isPresented: $addingIngredient) {
            NavigationStack {
                IngredientPicker { food in
                    drafts.append(IngredientDraft(food: food, grams: defaultGrams(for: food)))
                }
            }
        }
    }

    private func defaultGrams(for food: Food) -> Double {
        food.servings.first?.grams ?? 100
    }

    private func save() {
        guard isValid else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let recipe {
                recipe.name = trimmed
                recipe.servings = servings
                recipe.cookedWeightG = cookedWeight
                recipe.updatedAt = .now
                let old = recipe.ingredients
                recipe.ingredients = []
                old.forEach(context.delete)
                let fresh = drafts.map { RecipeIngredient(food: $0.food, grams: $0.grams) }
                fresh.forEach(context.insert)
                recipe.ingredients = fresh
            } else {
                let created = Recipe(name: trimmed, servings: servings, cookedWeightG: cookedWeight)
                context.insert(created)
                let fresh = drafts.map { RecipeIngredient(food: $0.food, grams: $0.grams) }
                fresh.forEach(context.insert)
                created.ingredients = fresh
            }
            try context.save()
            dismiss()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}

/// Parses a number typed with either decimal separator. `nil` when empty or invalid.
private func parseNumber(_ text: String) -> Double? {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return nil }
    return Double(trimmed.replacingOccurrences(of: ",", with: "."))
}

/// Picks one food from the library as a recipe ingredient (T059).
private struct IngredientPicker: View {
    var onPick: (Food) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Food> { !$0.isArchived }, sort: \Food.name) private var foods: [Food]
    @State private var search = ""

    private var matches: [Food] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? foods : foods.filter { $0.name.localizedStandardContains(q) }
    }

    var body: some View {
        List(matches) { food in
            Button {
                onPick(food)
                dismiss()
            } label: {
                VStack(alignment: .leading) {
                    Text(food.name)
                    if let brand = food.brand {
                        Text(brand).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .searchable(text: $search)
        .navigationTitle("Ingrediente")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SvotaoButton(.close, role: .close) { dismiss() }
            }
        }
    }
}
