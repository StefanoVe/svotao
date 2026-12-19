import NutritionCore
import SwiftData
import SwiftUI

extension Recipe {
    var ingredientValues: [RecipeIngredientValue] {
        ingredients.compactMap { ingredient in
            ingredient.food.map { RecipeIngredientValue(nutrientsPer100: $0.nutrients, grams: ingredient.grams) }
        }
    }

    var perServing: Nutrients { RecipeMath.perServing(ingredientValues, servings: servings) }
}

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
                    LogFoodScreen(subject: .recipe(recipe), day: day, slot: slot, origin: .manual, onLogged: onDone)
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
                    Button("Modifica") { editing = recipe }
                }
            }
        }
        .navigationTitle("Ricette")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SvotaoButton(.add) { creating = true }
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
