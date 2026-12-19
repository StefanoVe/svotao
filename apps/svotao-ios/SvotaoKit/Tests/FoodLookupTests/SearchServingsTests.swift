import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

private func remoteProduct(barcode: String = "", name: String = "Biscotti", servingSize: String? = nil,
    servingGrams: Double? = nil, servings: [Serving] = [], kcal: Double = 480
) -> RemoteProduct {
    RemoteProduct(barcode: barcode, name: name, brand: nil, quantity: nil, servingSize: servingSize, servingGrams: servingGrams, basis: .per100g,
        nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 60, protein: 8),
        missingFields: [], servings: servings)
}

@Suite("Search candidate servings")
struct SearchServingsTests {
    static let portion = Serving(label: "porzione", grams: 25)

    static let servingCases: [Row<(servingSize: String?, servingGrams: Double?, expected: [Serving])>] = [
        .init("OFF serving grams become one serving with its size label", ("2 biscotti (30 g)", 30, [Serving(label: "2 biscotti (30 g)", grams: 30)])),
        .init("missing serving size falls back to the portion label", (nil, 25, [portion])),
        .init("empty serving size falls back to the portion label", ("", 25, [portion])),
        .init("no serving grams leaves servings empty", ("30 g", nil, [])),
        .init("zero serving grams leaves servings empty", ("30 g", 0, [])),
    ]

    @Test(arguments: servingCases)
    func offServingsFromGrams(_ testCase: Row<(servingSize: String?, servingGrams: Double?, expected: [Serving])>) {
        let candidate = SearchCandidate(remote: remoteProduct(servingSize: testCase.value.servingSize, servingGrams: testCase.value.servingGrams),
            provider: .openFoodFacts)
        #expect(candidate.servings == testCase.value.expected)
    }

    @Test func remoteServingsWinOverServingGrams() {
        let explicit = [Serving(label: "fetta", grams: 12)]
        let remote = remoteProduct(servingSize: "30 g", servingGrams: 30, servings: explicit)
        #expect(SearchCandidate(remote: remote, provider: .yazio).servings == explicit)
    }

    @Test func deduplicateKeepsServingsFromDuplicateWhenWinnerHasNone() {
        let winner = SearchCandidate(remote: remoteProduct(barcode: "8000999", servingGrams: nil), provider: .openFoodFacts)
        let duplicate = SearchCandidate(remote: remoteProduct(barcode: "8000999", servingSize: "1 barretta", servingGrams: 40), provider: .yazio)
        let survivors = SearchRanking.deduplicate([duplicate, winner])
        #expect(survivors.count == 1)
        #expect(survivors.first?.provider == .openFoodFacts)
        #expect(survivors.first?.id == winner.id)
        #expect(survivors.first?.servings == [Serving(label: "1 barretta", grams: 40)])
    }
}
