import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

private func remoteProduct(
    barcode: String = "", name: String = "Biscotti", servingSize: String? = nil,
    servingGrams: Double? = nil, servings: [Serving] = [], kcal: Double = 480
) -> RemoteProduct {
    RemoteProduct(
        barcode: barcode, name: name, brand: nil, quantity: nil, servingSize: servingSize,
        servingGrams: servingGrams, basis: .per100g,
        nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 60, protein: 8),
        missingFields: [], servings: servings)
}

@Suite("Search candidate servings")
struct SearchServingsTests {
    @Test func offServingGramsBecomeOneServingWithItsSizeLabel() {
        let remote = remoteProduct(servingSize: "2 biscotti (30 g)", servingGrams: 30)
        let candidate = SearchCandidate(remote: remote, provider: .openFoodFacts)
        #expect(candidate.servings == [Serving(label: "2 biscotti (30 g)", grams: 30)])
    }

    @Test func missingServingSizeFallsBackToPortionLabel() {
        let withoutSize = SearchCandidate(
            remote: remoteProduct(servingSize: nil, servingGrams: 25), provider: .openFoodFacts)
        #expect(withoutSize.servings == [Serving(label: "porzione", grams: 25)])
        let emptySize = SearchCandidate(
            remote: remoteProduct(servingSize: "", servingGrams: 25), provider: .openFoodFacts)
        #expect(emptySize.servings == [Serving(label: "porzione", grams: 25)])
    }

    @Test func remoteServingsWinOverServingGrams() {
        let explicit = [Serving(label: "fetta", grams: 12)]
        let remote = remoteProduct(servingSize: "30 g", servingGrams: 30, servings: explicit)
        #expect(SearchCandidate(remote: remote, provider: .yazio).servings == explicit)
    }

    @Test func noServingGramsOrZeroGramsLeavesServingsEmpty() {
        #expect(SearchCandidate(remote: remoteProduct(servingGrams: nil), provider: .openFoodFacts).servings.isEmpty)
        #expect(SearchCandidate(remote: remoteProduct(servingGrams: 0), provider: .openFoodFacts).servings.isEmpty)
    }

    @Test func deduplicateKeepsServingsFromDuplicateWhenWinnerHasNone() {
        let winner = SearchCandidate(
            remote: remoteProduct(barcode: "8000999", servingGrams: nil), provider: .openFoodFacts)
        let duplicate = SearchCandidate(
            remote: remoteProduct(barcode: "8000999", servingSize: "1 barretta", servingGrams: 40),
            provider: .yazio)
        let survivors = SearchRanking.deduplicate([duplicate, winner])
        #expect(survivors.count == 1)
        #expect(survivors.first?.provider == .openFoodFacts)
        #expect(survivors.first?.id == winner.id)
        #expect(survivors.first?.servings == [Serving(label: "1 barretta", grams: 40)])
    }

    @Test func withServingsKeepsEveryOtherFieldAndId() {
        let original = SearchCandidate(
            provider: .yazio, name: "Riso", brand: "Marca", barcode: "123", productId: "p-1",
            basis: .per100g, nutrients: Nutrients(kcal: 350, fat: 1, carbs: 78, protein: 7),
            missingFields: [.salt], rankScore: 42, isVerified: true, servings: [],
            categoryKey: "cereali", isAIEstimate: true)
        let updated = original.withServings([Serving(label: "porzione", grams: 80)])
        #expect(updated.id == original.id)
        #expect(updated.servings == [Serving(label: "porzione", grams: 80)])
        #expect(updated.name == original.name)
        #expect(updated.brand == original.brand)
        #expect(updated.barcode == original.barcode)
        #expect(updated.productId == original.productId)
        #expect(updated.basis == original.basis)
        #expect(updated.nutrients == original.nutrients)
        #expect(updated.missingFields == original.missingFields)
        #expect(updated.rankScore == original.rankScore)
        #expect(updated.isVerified == original.isVerified)
        #expect(updated.categoryKey == original.categoryKey)
        #expect(updated.isAIEstimate == original.isAIEstimate)
    }
}
