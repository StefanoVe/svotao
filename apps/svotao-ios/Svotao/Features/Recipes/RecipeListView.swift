import NutritionCore
import SwiftData
import SwiftUI

extension Recipe {
    /// Ingredient values for the nutrition math (data-model.md `Recipe.ingredients`).
    var ingredientValues: [RecipeIngredientValue] {
        ingredients.compactMap { ingredient in
            ingredient.food.map { RecipeIngredientValue(nutrientsPer100: $0.nutrients, grams: ingredient.grams) }
        }
    }

    /// Nutrition of one serving, derived and never stored (RecipeMath, T055).
    var perServing: Nutrients { RecipeMath.perServing(ingredientValues, servings: servings) }
}

/// Recipes: list with per-serving kcal, create, edit, and log (T059, FR-014).
/// Pushed inside the Add sheet's navigation stack, so it does not wrap its own stack.
struct RecipeListView: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @State private var editing: Recipe?
    @State private var creating = false

    var body: some View {
        List {
            if recipes.isEmpty {
                ContentUnavailableView(
                    "Nessuna ricetta",
                    systemImage: "fork.knife",
                    description: Text("Crea una ricetta dagli ingredienti del tuo archivio."))
            }
            ForEach(recipes) { recipe in
                NavigationLink {
                    RecipeLogView(recipe: recipe, day: day, slot: slot, onDone: onDone)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(recipe.name)
                            Text("\(recipe.servings) porzioni")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(recipe.perServing.kcal.rounded())) kcal/porzione")
                            .font(.caption)
                            .monospacedDigit()
                    }
                }
                .swipeActions {
                    Button("Modifica") { editing = recipe }.tint(.blue)
                }
            }
        }
        .navigationTitle("Ricette")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Nuova ricetta")
            }
        }
        .sheet(item: $editing) { recipe in
            NavigationStack { RecipeEditorView(recipe: recipe) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { RecipeEditorView(recipe: nil) }
        }
    }
}
