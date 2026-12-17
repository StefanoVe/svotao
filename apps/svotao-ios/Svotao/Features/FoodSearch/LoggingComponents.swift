import FoodLookup
import Foundation

extension NutrientDraft {
    /// Draft from an Open Food Facts product. Missing required values stay empty and are highlighted.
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
