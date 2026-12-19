import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

typealias OFFNutrientCase = (fixture: String, barcode: String, expectedKcal: Double, expectedMissing: Set<NutrientKey>,
    expectedFat: Double, expectedProtein: Double, expectedCarbs: Double
)
typealias OFFBasisCase = (nutritionDataPer: String?, quantity: String?, expected: Basis)

@Suite("OFF decoding")
struct OFFDecodingTests {
    static let nutrientDerivationCases: [Row<OFFNutrientCase>] = [
        .init("missing required nutrients are listed and zeroed",
              ("product-missing-nutrients", "3017620422003", 539, [.fat, .protein], 0, 0, 57.5)),
        .init("kj only derives kcal from kilojoules", ("product-kj-only", "5449000000996", 185 / 4.184, [], 0, 0, 10.9)),
    ]

    static let basisCases: [Row<OFFBasisCase>] = [
        .init("100g with 330 ml quantity is per 100 ml", ("100g", "330 ml", .per100ml)),
        .init("100ml per field is per 100 ml", ("100ml", nil, .per100ml)),
        .init("litres quantity is per 100 ml", (nil, "1,5 l", .per100ml)),
        .init("centilitres quantity is per 100 ml", (nil, "25 cl", .per100ml)),
        .init("grams with a trailing word is per 100 g", ("100g", "400 g e", .per100g)),
        .init("milligrams quantity is per 100 g", ("100g", "10 mg", .per100g)),
    ]

    static func decodeProduct(_ fixture: String) throws -> OFFProductResponse {
        try JSONDecoder().decode(OFFProductResponse.self, from: fixtureData(fixture, in: "off"))
    }

    @Test func foundProductMapsNameBrandAndNutrients() throws {
        let product = try #require(Self.decodeProduct("product-found").found(barcode: "5449000000996"))
        #expect(product.barcode == "5449000000996")
        #expect(product.name == "Coca-Cola")
        #expect(product.brand == "COCA-COLA SERVICES SA/NV")
        #expect(product.quantity == "330 ml")
        #expect(product.servingSize == "1 portion (330 ml)")
        #expect(product.servingGrams == 330)
        #expect(product.basis == .per100ml)
        #expect(product.missingFields.isEmpty)
        #expect(abs(product.nutrients.kcal - 44) < 0.001)
        #expect(abs(product.nutrients.carbs - 10.9) < 0.001)
        #expect(product.nutrients.fat == 0)
        #expect(product.nutrients.protein == 0)
        #expect(product.nutrients.sugars != nil)
        #expect(abs((product.nutrients.kj ?? 0) - 185) < 0.5)
    }

    @Test func nutellaWithGramBasisAndBrandPrefersFirstBrand() throws {
        let product = try #require(Self.decodeProduct("product-found-nutella").found(barcode: "3017620422003"))
        #expect(product.barcode == "3017620422003")
        #expect(product.name == "Nutella")
        #expect(product.brand == "Ferrero")
        #expect(product.basis == .per100g)
        #expect([product.nutrients.kcal, product.nutrients.fat, product.nutrients.saturatedFat, product.nutrients.carbs,
                 product.nutrients.sugars, product.nutrients.protein, product.nutrients.salt] == [539, 30.9, 10.6, 57.5, 56.3, 6.3, 0.107])
        #expect(product.missingFields.isEmpty)
    }

    @Test func italianNameIsPreferredOverProductName() throws {
        #expect(try #require(Self.decodeProduct("product-found").found(barcode: "5449000000996")).name == "Coca-Cola")
        let onlyEnglish = try JSONDecoder().decode(OFFProduct.self, from: Data(#"{"code":"1","product_name":"Only English name"}"#.utf8))
        #expect(onlyEnglish.remoteProduct(fallbackBarcode: "1").name == "Only English name")
    }

    @Test(arguments: nutrientDerivationCases)
    func nutrientDerivation(_ testCase: Row<OFFNutrientCase>) throws {
        let product = try #require(Self.decodeProduct(testCase.value.fixture).found(barcode: testCase.value.barcode))
        #expect(product.missingFields == testCase.value.expectedMissing)
        #expect(abs(product.nutrients.kcal - testCase.value.expectedKcal) < 0.0001)
        #expect([product.nutrients.fat, product.nutrients.protein, product.nutrients.carbs]
            == [testCase.value.expectedFat, testCase.value.expectedProtein, testCase.value.expectedCarbs])
    }

    @Test func notFoundResponseHasNoProduct() throws {
        let response = try Self.decodeProduct("product-notfound")
        #expect(response.product == nil)
        #expect(response.found(barcode: "0000000000017") == nil)
    }

    @Test func searchPageMapsHitsAndPagination() throws {
        let response = try JSONDecoder().decode(OFFSearchResponse.self, from: fixtureData("search-page", in: "off"))
        let page = response.page(requestedPage: 1)
        #expect(page.page == 1)
        #expect(page.pageCount == 2000)
        #expect(page.totalCount == 10000)
        #expect(page.items.count == 5)
        let first = try #require(page.items.first)
        #expect(first.barcode == "0867463000400")
        #expect(first.name == "Pasta Sauce, Pasta")
        #expect(first.brand == "mamma-gulotta-s")
        #expect(first.servingGrams == 125)
        #expect(first.nutrients.kcal == 48)
        #expect(first.nutrients.carbs == 8)
        #expect(first.nutrients.protein == 1.6)
        #expect(first.missingFields.isEmpty)
        #expect(first.basis == .per100g)
    }

    @Test func numbersAsStringsAreAccepted() throws {
        let product = try #require(Self.decodeProduct("product-number-strings").found(barcode: "1"))
        #expect(product.servingGrams == 56)
        #expect(abs(product.nutrients.kcal - 357.1) < 0.001)
        #expect(product.nutrients.fat == 1.8)
        #expect(product.nutrients.carbs == 75)
        #expect(product.missingFields.isEmpty)
    }

    @Test(arguments: basisCases)
    func basisIsMillilitresFromQuantityOrPerField(_ testCase: Row<OFFBasisCase>) {
        #expect(OFFProduct.basis(nutritionDataPer: testCase.value.nutritionDataPer, quantity: testCase.value.quantity) == testCase.value.expected)
    }
}
