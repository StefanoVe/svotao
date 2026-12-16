import Foundation

/// One ingredient of a recipe, as needed for nutrition math (data-model.md `RecipeIngredient`).
public struct RecipeIngredientValue: Sendable, Equatable {
    /// The food's nutrition values per 100 g/ml.
    public var nutrientsPer100: Nutrients
    /// Amount used in the recipe, in grams (or ml).
    public var grams: Double

    public init(nutrientsPer100: Nutrients, grams: Double) {
        self.nutrientsPer100 = nutrientsPer100
        self.grams = grams
    }
}

/// Nutrition of a recipe, derived from its ingredients and never stored (data-model.md `Recipe`).
public enum RecipeMath {
    /// Absolute nutrition of all ingredients together.
    public static func total(_ ingredients: [RecipeIngredientValue]) -> Nutrients {
        Nutrients.total(ingredients.map { $0.nutrientsPer100.forAmount($0.grams) })
    }

    /// Nutrition of one serving: `total` divided by `servings`. Values below 1 are treated as 1.
    public static func perServing(_ ingredients: [RecipeIngredientValue], servings: Int) -> Nutrients {
        total(ingredients).scaled(by: 1 / Double(max(servings, 1)))
    }

    /// Nutrition per 100 g of the finished dish. Uses `cookedWeightG` when given, otherwise the
    /// sum of the ingredient grams. Returns `.zero` when that weight is not positive.
    public static func per100g(_ ingredients: [RecipeIngredientValue], cookedWeightG: Double?) -> Nutrients {
        let weight = cookedWeightG ?? ingredients.reduce(0) { $0 + $1.grams }
        guard weight > 0 else { return .zero }
        return total(ingredients).scaled(by: 100 / weight)
    }
}
