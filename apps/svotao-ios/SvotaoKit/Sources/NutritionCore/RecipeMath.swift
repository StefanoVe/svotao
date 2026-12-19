import Foundation

public struct RecipeIngredientValue: Sendable, Equatable {
    public var nutrientsPer100: Nutrients
    public var grams: Double

    public init(nutrientsPer100: Nutrients, grams: Double) {
        self.nutrientsPer100 = nutrientsPer100
        self.grams = grams
    }
}

public enum RecipeMath {
    public static func total(_ ingredients: [RecipeIngredientValue]) -> Nutrients {
        Nutrients.total(ingredients.map { $0.nutrientsPer100.forAmount($0.grams) })
    }

    public static func perServing(_ ingredients: [RecipeIngredientValue], servings: Int) -> Nutrients {
        total(ingredients).scaled(by: 1 / Double(max(servings, 1)))
    }

    public static func per100g(_ ingredients: [RecipeIngredientValue], cookedWeightG: Double?) -> Nutrients {
        let weight = cookedWeightG ?? ingredients.reduce(0) { $0 + $1.grams }
        guard weight > 0 else { return .zero }
        return total(ingredients).scaled(by: 100 / weight)
    }
}
