import FoodLookup
import Foundation
import NutritionCore
import SwiftData

@MainActor
struct OnlineFoodSaver {
    let context: ModelContext

    func saveOnline(_ product: RemoteProduct, scannedBarcode: String? = nil, eans: [String] = []) throws -> Food {
        let source = Self.foodSource(product.source)
        let productId = product.sourceProductId
        let explicitBarcode = Self.nonEmpty(scannedBarcode) ?? Self.nonEmpty(product.barcode)

        if let existing = try existingFood(source: source, productId: productId, barcode: explicitBarcode) {
            if existing.categoryKey == nil, let key = product.categoryKey {
                existing.categoryKey = key
                try? context.save()
            }
            return existing
        }
        guard product.missingFields.isEmpty else { throw RepositoryError.incompleteProduct }

        var barcode = explicitBarcode
        if barcode == nil, product.source == .yazio {
            barcode = try uniqueEan(eans)
        }
        let food = Food(
            name: product.name.trimmingCharacters(in: .whitespacesAndNewlines),
            brand: Self.nonEmpty(product.brand), barcode: barcode, basis: product.basis,
            nutrients: product.nutrients, servings: Self.servings(of: product), source: source,
            consistencyWarning: NutrientValidation.validate(product.nutrients, basis: product.basis).consistencyWarning)
        food.secondarySourceRaw = product.secondarySource.map { Self.foodSource($0).rawValue }
        food.sourceProductId = productId
        food.sourceFetchedAt = .now
        food.categoryKey = product.categoryKey
        if product.source == .openFoodFacts { food.offLastFetched = .now }
        context.insert(food)
        try context.save()
        return food
    }

    func updateFromSource(_ food: Food, with product: RemoteProduct) throws {
        guard product.missingFields.isEmpty else { throw RepositoryError.incompleteProduct }
        let now = Date.now
        food.name = product.name.trimmingCharacters(in: .whitespacesAndNewlines)
        food.brand = Self.nonEmpty(product.brand)
        food.basis = product.basis
        food.nutrients = product.nutrients
        food.servings = Self.servings(of: product)
        food.consistencyWarning = NutrientValidation.validate(product.nutrients, basis: product.basis).consistencyWarning
        food.categoryKey = product.categoryKey ?? food.categoryKey
        food.sourceFetchedAt = now
        if product.source == .openFoodFacts { food.offLastFetched = now }
        food.updatedAt = now
        try context.save()
    }

    func hasNewerValues(_ food: Food, comparedTo product: RemoteProduct) -> Bool {
        let n = food.nutrients
        let p = product.nutrients
        let missing = product.missingFields
        return (!missing.contains(.kcal) && Self.differs(stored: n.kcal, fresh: p.kcal))
            || (!missing.contains(.fat) && Self.differs(stored: n.fat, fresh: p.fat))
            || (!missing.contains(.carbs) && Self.differs(stored: n.carbs, fresh: p.carbs))
            || (!missing.contains(.protein) && Self.differs(stored: n.protein, fresh: p.protein))
    }

    private func existingFood(source: FoodSource, productId: String?, barcode: String?) throws -> Food? {
        let sourceRaw = source.rawValue
        if let productId {
            var descriptor = FetchDescriptor<Food>(predicate: #Predicate {
                $0.sourceRaw == sourceRaw && $0.sourceProductId == productId
            })
            descriptor.fetchLimit = 1
            if let hit = try context.fetch(descriptor).first { return hit }
        }
        if let barcode {
            return try FoodRepository(context: context).food(barcode: barcode)
        }
        return nil
    }

    private func uniqueEan(_ eans: [String]) throws -> String? {
        let codes = Set(eans.compactMap { Self.nonEmpty($0) })
        guard codes.count == 1, let code = codes.first else { return nil }
        let taken = try FoodRepository(context: context).food(barcode: code) != nil
        return taken ? nil : code
    }

    private static func servings(of product: RemoteProduct) -> [Serving] {
        if !product.servings.isEmpty { return product.servings }
        guard let grams = product.servingGrams, grams > 0 else { return [] }
        return [Serving(label: String(localized: "porzione"), grams: grams)]
    }

    private static func differs(stored: Double, fresh: Double) -> Bool {
        if stored == 0 { return fresh != 0 }
        return abs(fresh - stored) / abs(stored) > 0.005
    }

    private static func foodSource(_ source: ProductSource) -> FoodSource {
        switch source {
        case .openFoodFacts: .openFoodFacts
        case .yazio: .yazio
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
