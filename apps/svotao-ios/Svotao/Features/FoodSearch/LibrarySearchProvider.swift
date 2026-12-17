import FoodLookup
import Foundation
import NutritionCore

/// The local food library as a merged-search source (spec 002). No debounce, no minimum length and no
/// request budget: it works offline and is queried on every keystroke.
///
/// SwiftData's `ModelContext` is not `Sendable`, so the provider holds a main-actor closure instead of the
/// context. `Dependencies.makeMergedSearch(context:)` builds the closure.
struct LibrarySearchProvider: SearchProvider {
    let fetch: @MainActor @Sendable (String) -> [SearchCandidate]

    var id: ProviderID { .library }
    var debounce: Duration { .zero }
    var minimumCharacters: Int { 0 }

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        let items = await fetch(query)
        return SearchPage(items: items, hasMore: false)
    }

    /// Maps library foods to search rows. Runs on the main actor with the foods it was given.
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
                servings: food.servings)
        }
    }
}
