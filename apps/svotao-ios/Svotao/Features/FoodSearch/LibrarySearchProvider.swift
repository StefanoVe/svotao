import FoodLookup
import Foundation
import NutritionCore

struct LibrarySearchProvider: SearchProvider {
    let fetch: @MainActor @Sendable (String) -> [SearchCandidate]

    var id: ProviderID { .library }
    var debounce: Duration { .zero }
    var minimumCharacters: Int { 0 }

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        let items = await fetch(query)
        return SearchPage(items: items, hasMore: false)
    }

    @MainActor
    static func candidates(from foods: [Food]) -> [SearchCandidate] {
        foods.map { food in
            SearchCandidate(
                provider: .library,
                name: food.name,
                brand: food.brand,
                barcode: food.barcode,
                productId: food.id.uuidString,
                basis: food.basis,
                nutrients: food.nutrients,
                missingFields: [],
                rankScore: 0,
                isVerified: false,
                servings: food.servings,
                isAIEstimate: food.source == .aiEstimate,
                lastPortion: food.lastUsablePortion)
        }
    }
}
