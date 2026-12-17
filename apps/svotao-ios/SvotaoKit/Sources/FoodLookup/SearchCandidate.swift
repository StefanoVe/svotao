import Foundation
import NutritionCore

/// A catalogue that the merged search can query.
public enum ProviderID: String, Sendable, Hashable, CaseIterable {
    case library, openFoodFacts, yazio
}

/// One row of a search result, from any provider, already in Svotao's nutrition model.
public struct SearchCandidate: Sendable, Equatable, Identifiable {
    public let provider: ProviderID
    public let name: String
    public let brand: String?
    public let barcode: String?
    /// The id inside `provider`: the library `Food.id`, the OFF barcode or the YAZIO `product_id`.
    public let productId: String
    public let basis: Basis
    /// Per 100 g or per 100 ml (`basis`).
    public let nutrients: Nutrients
    /// Required values (kcal, fat, carbs, protein) that the provider did not return.
    public let missingFields: Set<NutrientKey>
    /// Provider ranking, used only to break ties.
    public let rankScore: Double
    public let isVerified: Bool
    public let servings: [Serving]
    /// Icon name from `FoodCategoryIcon`, when the provider returned a mapped category.
    public let categoryKey: String?

    public var id: String { "\(provider.rawValue):\(productId)" }

    /// True when every required value is known.
    public var isComplete: Bool { missingFields.isEmpty }

    public init(
        provider: ProviderID, name: String, brand: String? = nil, barcode: String? = nil, productId: String,
        basis: Basis, nutrients: Nutrients, missingFields: Set<NutrientKey> = [], rankScore: Double = 0,
        isVerified: Bool = false, servings: [Serving] = [], categoryKey: String? = nil
    ) {
        self.provider = provider
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.productId = productId
        self.basis = basis
        self.nutrients = nutrients
        self.missingFields = missingFields
        self.rankScore = rankScore
        self.isVerified = isVerified
        self.servings = servings
        self.categoryKey = categoryKey
    }

    /// Maps an Open Food Facts product. `productId` is the barcode, `barcode` is set only when it is known.
    public init(remote: RemoteProduct, provider: ProviderID) {
        self.init(
            provider: provider,
            name: remote.name,
            brand: remote.brand,
            barcode: remote.barcode.isEmpty ? nil : remote.barcode,
            productId: remote.sourceProductId ?? remote.barcode,
            basis: remote.basis,
            nutrients: remote.nutrients,
            missingFields: remote.missingFields,
            rankScore: 0,
            isVerified: false,
            servings: remote.servings,
            categoryKey: remote.categoryKey)
    }
}
