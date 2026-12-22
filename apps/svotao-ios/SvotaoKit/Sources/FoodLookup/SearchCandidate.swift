import Foundation
import NutritionCore

public enum ProviderID: String, Sendable, Hashable, CaseIterable {
    case library, openFoodFacts, yazio
}

public struct SearchCandidate: Sendable, Equatable, Identifiable {
    public let provider: ProviderID
    public let name: String
    public let brand: String?
    public let barcode: String?
    public let productId: String
    public let basis: Basis
    public let nutrients: Nutrients
    public let missingFields: Set<NutrientKey>
    public let rankScore: Double
    public let isVerified: Bool
    public let servings: [Serving]
    public let categoryKey: String?
    public let isAIEstimate: Bool
    public let lastPortion: LoggedPortion?

    public var id: String { "\(provider.rawValue):\(productId)" }

    public var isComplete: Bool { missingFields.isEmpty }

    public init(
        provider: ProviderID, name: String, brand: String? = nil, barcode: String? = nil, productId: String,
        basis: Basis, nutrients: Nutrients, missingFields: Set<NutrientKey> = [], rankScore: Double = 0,
        isVerified: Bool = false, servings: [Serving] = [], categoryKey: String? = nil,
        isAIEstimate: Bool = false, lastPortion: LoggedPortion? = nil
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
        self.isAIEstimate = isAIEstimate
        self.lastPortion = lastPortion
    }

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
            servings: Self.servings(for: remote),
            categoryKey: remote.categoryKey)
    }

    func withServings(_ servings: [Serving]) -> SearchCandidate {
        SearchCandidate(
            provider: provider, name: name, brand: brand, barcode: barcode, productId: productId,
            basis: basis, nutrients: nutrients, missingFields: missingFields, rankScore: rankScore,
            isVerified: isVerified, servings: servings, categoryKey: categoryKey,
            isAIEstimate: isAIEstimate, lastPortion: lastPortion)
    }

    private static func servings(for remote: RemoteProduct) -> [Serving] {
        guard remote.servings.isEmpty else { return remote.servings }
        guard let grams = remote.servingGrams, grams > 0 else { return [] }
        let label = remote.servingSize.flatMap { $0.isEmpty ? nil : $0 } ?? "porzione"
        return [Serving(label: label, grams: grams)]
    }
}
