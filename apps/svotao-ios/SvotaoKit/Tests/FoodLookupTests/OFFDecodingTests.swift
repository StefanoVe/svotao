import Foundation
import Testing
import NutritionCore
@testable import FoodLookup

/// Loads a recorded response from `Tests/Fixtures/off`.
func offFixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "off"))
    return try Data(contentsOf: url)
}

/// Serves one fixed response and records the requests it receives.
actor MockTransport: HTTPTransport {
    struct Reply: Sendable {
        var status: Int
        var body: Data
        var headers: [String: String] = [:]
    }

    private var replies: [Reply]
    private(set) var requests: [URLRequest] = []
    private let failure: URLError?

    init(replies: [Reply], failure: URLError? = nil) {
        self.replies = replies
        self.failure = failure
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        if let failure { throw failure }
        let reply = replies.isEmpty ? Reply(status: 500, body: Data()) : replies.removeFirst()
        let response = HTTPURLResponse(
            url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
        return (reply.body, response)
    }
}

@Suite("OFF decoding")
struct OFFDecodingTests {
    @Test func foundProductMapsNameBrandAndNutrients() throws {
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-found"))
        let product = try #require(response.found(barcode: "5449000000996"))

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
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-found-nutella"))
        let product = try #require(response.found(barcode: "3017620422003"))

        #expect(product.barcode == "3017620422003")
        #expect(product.name == "Nutella")
        #expect(product.brand == "Ferrero")
        #expect(product.basis == .per100g)
        #expect(product.nutrients.kcal == 539)
        #expect(product.nutrients.fat == 30.9)
        #expect(product.nutrients.saturatedFat == 10.6)
        #expect(product.nutrients.carbs == 57.5)
        #expect(product.nutrients.sugars == 56.3)
        #expect(product.nutrients.protein == 6.3)
        #expect(product.nutrients.salt == 0.107)
        #expect(product.missingFields.isEmpty)
    }

    @Test func italianNameIsPreferredOverProductName() throws {
        // The Coca-Cola fixture has product_name "Coca-Cola Original" and product_name_it "Coca-Cola".
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-found"))
        let product = try #require(response.found(barcode: "5449000000996"))
        #expect(product.name == "Coca-Cola")

        let onlyEnglish = try JSONDecoder().decode(
            OFFProduct.self, from: Data(#"{"code":"1","product_name":"Only English name"}"#.utf8))
        #expect(onlyEnglish.remoteProduct(fallbackBarcode: "1").name == "Only English name")
    }

    @Test func missingRequiredNutrientsAreListedAndZeroed() throws {
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-missing-nutrients"))
        let product = try #require(response.found(barcode: "3017620422003"))

        #expect(product.missingFields == [.fat, .protein])
        #expect(product.nutrients.fat == 0)
        #expect(product.nutrients.protein == 0)
        #expect(product.nutrients.kcal == 539)
        #expect(product.nutrients.carbs == 57.5)
    }

    @Test func kjOnlyDerivesKcalFromKilojoules() throws {
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-kj-only"))
        let product = try #require(response.found(barcode: "5449000000996"))

        #expect(product.missingFields.isEmpty)
        let kj = try #require(product.nutrients.kj)
        #expect(abs(product.nutrients.kcal - kj / 4.184) < 0.0001)
        #expect(abs(product.nutrients.kcal - 185 / 4.184) < 0.0001)
    }

    @Test func notFoundResponseHasNoProduct() throws {
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: offFixture("product-notfound"))
        #expect(response.product == nil)
        #expect(response.found(barcode: "0000000000017") == nil)
    }

    @Test func searchPageMapsHitsAndPagination() throws {
        let response = try JSONDecoder().decode(OFFSearchResponse.self, from: offFixture("search-page"))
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
        let json = """
        {"status":"success","product":{"code":"1","product_name":"Test",
          "serving_quantity":"56","nutrition_data_per":"100g",
          "nutriments":{"energy-kcal_100g":"357,1","fat_100g":"1.8","carbohydrates_100g":75,
                        "proteins_100g":"10.7","odd":{"x":1}}}}
        """
        let response = try JSONDecoder().decode(OFFProductResponse.self, from: Data(json.utf8))
        let product = try #require(response.found(barcode: "1"))
        #expect(product.servingGrams == 56)
        #expect(abs(product.nutrients.kcal - 357.1) < 0.001)
        #expect(product.nutrients.fat == 1.8)
        #expect(product.nutrients.carbs == 75)
        #expect(product.missingFields.isEmpty)
    }

    @Test func basisIsMillilitresFromQuantityOrPerField() {
        #expect(OFFProduct.basis(nutritionDataPer: "100g", quantity: "330 ml") == .per100ml)
        #expect(OFFProduct.basis(nutritionDataPer: "100ml", quantity: nil) == .per100ml)
        #expect(OFFProduct.basis(nutritionDataPer: nil, quantity: "1,5 l") == .per100ml)
        #expect(OFFProduct.basis(nutritionDataPer: nil, quantity: "25 cl") == .per100ml)
        #expect(OFFProduct.basis(nutritionDataPer: "100g", quantity: "400 g e") == .per100g)
        #expect(OFFProduct.basis(nutritionDataPer: "100g", quantity: "10 mg") == .per100g)
    }
}
