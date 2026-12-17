import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

func yazioFixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "yazio-api"))
    return try Data(contentsOf: url)
}

@Suite("YAZIO client: decoding, mapping, requests and errors")
struct YazioClientTests {
    static let nutellaBarcode = "3017620422003"
    static let nutellaProductId = "fd2a18dd-dd38-4f77-a771-41abc6e5f397"
    static let italian = Locale(identifier: "it_IT")

    static func client(
        replies: [MockTransport.Reply], failure: URLError? = nil, bucket: TokenBucket? = nil
    ) -> (YazioClient, MockTransport) {
        let transport = MockTransport(replies: replies, failure: failure)
        let client = YazioClient(
            appVersion: "0.1.0", locale: italian, transport: transport,
            bucket: bucket ?? TokenBucket(capacity: 30, refillPer: .seconds(60)))
        return (client, transport)
    }

    static func ok(_ name: String) throws -> MockTransport.Reply {
        .init(status: 200, body: try yazioFixture(name))
    }

    static func close(_ value: Double?, _ expected: Double) -> Bool {
        guard let value else { return false }
        return abs(value - expected) < 1e-9
    }

    // MARK: - Search hits

    @Test func textSearchDecodesEveryHitWithNamesProducerAndScaledValues() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("search-text-nutella")])
        let results = try await client.search(text: "nutella")

        #expect(results.count == 46)
        let first = try #require(results.first)
        #expect(first.provider == .yazio)
        #expect(first.name == "Nutella")
        #expect(first.brand == "Ferrero")
        #expect(first.barcode == nil)
        #expect(first.productId == "9ec42ccc-becf-11e6-be3b-e0071b8a8723")
        #expect(first.basis == .per100g)
        #expect(first.rankScore == 110)
        #expect(first.isVerified)
        #expect(first.isComplete)
        #expect(Self.close(first.nutrients.kcal, 539))
        #expect(Self.close(first.nutrients.fat, 30.9))
        #expect(Self.close(first.nutrients.carbs, 57.5))
        #expect(Self.close(first.nutrients.protein, 6.3))
        #expect(first.nutrients.sugars == nil)
        #expect(first.servings == [Serving(label: "porzione spalmata", grams: 15)])

        // The third hit has an empty producer, so no brand.
        #expect(results[2].brand == nil)
        #expect(!results[2].isVerified)
    }

    @Test func eanSearchDecodesHitsInScoreOrder() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("search-ean-3017620422003")])
        let results = try await client.search(text: Self.nutellaBarcode)

        #expect(results.count == 14)
        let first = try #require(results.first)
        #expect(first.name == "Nutella")
        #expect(first.productId == Self.nutellaProductId)
        #expect(first.rankScore == 110)
        #expect(first.servings == [Serving(label: "porzione", grams: 10)])
        #expect(results.map(\.rankScore) == results.map(\.rankScore).sorted(by: >))
    }

    @Test func hitsWithoutNameOrWithUnsupportedUnitAreHandled() async throws {
        let json = #"""
        [
          {"score":5,"name":"Uovo","product_id":"x1","base_unit":"piece","producer":"","is_verified":false,
           "serving":"piece","amount":50,
           "nutrients":{"energy.energy":1.5,"nutrient.fat":0.1,"nutrient.carb":0,"nutrient.protein":0.1}},
          {"name":"   ","product_id":"x2","base_unit":"g","nutrients":{}},
          {"name":"Acqua","product_id":"x3","base_unit":"ml","nutrients":{"energy.energy":0,"nutrient.carb":0,"nutrient.fat":0,"nutrient.protein":0}}
        ]
        """#
        let (client, _) = Self.client(replies: [.init(status: 200, body: Data(json.utf8))])
        let results = try await client.search(text: "uovo")

        #expect(results.map(\.name) == ["Uovo", "Acqua"])
        let egg = results[0]
        #expect(egg.missingFields == [.kcal, .fat, .carbs, .protein])
        #expect(!egg.isComplete)
        #expect(egg.nutrients.kcal == 0)
        #expect(egg.basis == .per100g)
        #expect(egg.servings == [Serving(label: "pezzo", grams: 50)])
        #expect(egg.brand == nil)

        let water = results[1]
        #expect(water.basis == .per100ml)
        #expect(water.isComplete)
    }

    // MARK: - Details

    @Test func detailMapsAllEightNutrientsServingsAndSource() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("detail-3017620422003")])
        let product = try await client.product(id: Self.nutellaProductId)

        #expect(product.name == "Nutella")
        #expect(product.brand == "Nutella")
        #expect(product.source == .yazio)
        #expect(product.secondarySource == nil)
        #expect(product.sourceProductId == Self.nutellaProductId)
        #expect(product.barcode == "")
        #expect(product.basis == .per100g)
        #expect(product.missingFields.isEmpty)
        #expect(Self.close(product.nutrients.kcal, 539))
        #expect(Self.close(product.nutrients.kj, 539 * 4.184))
        #expect(Self.close(product.nutrients.fat, 30.9))
        #expect(Self.close(product.nutrients.saturatedFat, 10.6))
        #expect(Self.close(product.nutrients.carbs, 57.5))
        #expect(Self.close(product.nutrients.sugars, 56.3))
        #expect(product.nutrients.fiber == nil)
        #expect(Self.close(product.nutrients.protein, 6.3))
        #expect(Self.close(product.nutrients.salt, 0.1))
        #expect(product.servings == [Serving(label: "porzione", grams: 10)])
        #expect(product.servingGrams == 10)
        #expect(product.eans == ["3017620422003"])
    }

    @Test func detailOfBiscuitsDecodesFiberAndPieceServing() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("detail-8000500310427")])
        let product = try await client.product(id: "d38e028c-c57c-4a80-861a-967d7d5d3ca2")

        #expect(product.name == "Nutella biscuits")
        #expect(Self.close(product.nutrients.kcal, 515))
        #expect(Self.close(product.nutrients.saturatedFat, 11.5))
        #expect(Self.close(product.nutrients.sugars, 35.8))
        #expect(Self.close(product.nutrients.fiber, 2))
        #expect(Self.close(product.nutrients.salt, 0.56))
        #expect(product.servings == [Serving(label: "pezzo", grams: 13.8)])
    }

    // MARK: - Barcode procedure

    @Test func barcodeLookupReturnsNutellaFromSearchThenDetail() async throws {
        let (client, transport) = Self.client(replies: [
            try Self.ok("search-ean-3017620422003"),
            try Self.ok("detail-3017620422003"),
        ])
        let product = try #require(try await client.product(barcode: Self.nutellaBarcode))

        #expect(product.name == "Nutella")
        #expect(product.barcode == Self.nutellaBarcode)
        #expect(product.sourceProductId == Self.nutellaProductId)
        #expect(await transport.requests.count == 2)
    }

    @Test func barcodeAbsentFromEveryEansReturnsNilAfterAtMostThreeDetails() async throws {
        let otherProduct = try Self.ok("detail-8000500310427")
        let (client, transport) = Self.client(replies: [
            try Self.ok("search-ean-3017620422003"), otherProduct, otherProduct, otherProduct,
        ])
        #expect(try await client.product(barcode: Self.nutellaBarcode) == nil)
        // One search and exactly three detail calls, for the three top hits.
        #expect(await transport.requests.count == 4)
    }

    @Test func deletedOrMissingDetailsDoNotConfirmTheBarcode() async throws {
        let deleted = Data(#"{"name":"Nutella","is_deleted":true,"eans":["3017620422003"],"nutrients":{},"base_unit":"g"}"#.utf8)
        let (client, transport) = Self.client(replies: [
            try Self.ok("search-ean-3017620422003"),
            .init(status: 200, body: deleted),
            .init(status: 404, body: Data()),
            .init(status: 404, body: Data()),
        ])
        #expect(try await client.product(barcode: Self.nutellaBarcode) == nil)
        #expect(await transport.requests.count == 4)
    }

    @Test func barcodeWithNoHitsMakesNoDetailCall() async throws {
        let (client, transport) = Self.client(replies: [.init(status: 200, body: Data("[]".utf8))])
        #expect(try await client.product(barcode: Self.nutellaBarcode) == nil)
        #expect(await transport.requests.count == 1)
    }

    // MARK: - Requests

    @Test func everyRequestSendsSexMaleAndNoAuthorizationOrYazioHeaders() async throws {
        let (client, transport) = Self.client(replies: [
            try Self.ok("search-ean-3017620422003"),
            try Self.ok("detail-3017620422003"),
        ])
        _ = try await client.product(barcode: Self.nutellaBarcode)

        let requests = await transport.requests
        #expect(requests.count == 2)
        for request in requests {
            let url = try #require(request.url)
            #expect(url.host == "yzapi.yazio.com")
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            if url.path.hasSuffix("/search") {
                #expect((components.queryItems ?? []).filter { $0.name == "sex" }.map(\.value) == ["male"])
            }

            let headers = request.allHTTPHeaderFields ?? [:]
            #expect(headers["Authorization"] == nil)
            #expect(headers["Cookie"] == nil)
            #expect(!headers.keys.contains { $0.lowercased().hasPrefix("x-yazio") })
            #expect(headers["User-Agent"] == "Svotao/0.1.0 (iOS)")
            #expect(headers["Accept"] == "application/json")
            #expect(request.httpShouldHandleCookies == false)
            #expect(request.timeoutInterval == 5)
        }

        let search = try #require(requests.first?.url)
        let query = Dictionary(
            uniqueKeysWithValues: (URLComponents(url: search, resolvingAgainstBaseURL: false)?.queryItems ?? [])
                .map { ($0.name, $0.value ?? "") })
        #expect(search.path == "/v22/products/search")
        #expect(query["query"] == Self.nutellaBarcode)
        #expect(query["countries"] == "IT")
        #expect(query["locales"] == "it_IT")

        #expect(requests[1].url?.path == "/v22/products/\(Self.nutellaProductId)")
        #expect(URLComponents(url: requests[1].url!, resolvingAgainstBaseURL: false)?.queryItems == nil)
    }

    // MARK: - Errors

    @Test func badRequest400IsDecodingError() async throws {
        let (client, _) = Self.client(replies: [.init(status: 400, body: try yazioFixture("error-400-missing-sex"))])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "nutella")
        }
        #expect(thrown == .decoding)
    }

    @Test func unexpectedJSONOn200IsDecodingError() async throws {
        let (client, _) = Self.client(replies: [.init(status: 200, body: Data("<html>".utf8))])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "nutella")
        }
        #expect(thrown == .decoding)
    }

    @Test func tooManyRequestsUsesRetryAfterHeader() async throws {
        let (client, _) = Self.client(replies: [.init(status: 429, body: Data(), headers: ["Retry-After": "7"])])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "nutella")
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(7)))
    }

    @Test func tooManyRequestsWithoutHeaderWaitsSixtySeconds() async throws {
        let (client, _) = Self.client(replies: [.init(status: 429, body: Data())])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(id: Self.nutellaProductId)
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(60)))
    }

    @Test func serverErrorIsServerWithStatus() async throws {
        let (client, _) = Self.client(replies: [.init(status: 503, body: Data())])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "nutella")
        }
        #expect(thrown == .server(503))
    }

    @Test func timeoutAndNoNetworkMapToTimeoutAndOffline() async throws {
        let (timeoutClient, _) = Self.client(replies: [], failure: URLError(.timedOut))
        let timeout = await #expect(throws: LookupError.self) {
            _ = try await timeoutClient.search(text: "nutella")
        }
        #expect(timeout == .timeout)

        let (offlineClient, _) = Self.client(replies: [], failure: URLError(.notConnectedToInternet))
        let offline = await #expect(throws: LookupError.self) {
            _ = try await offlineClient.search(text: "nutella")
        }
        #expect(offline == .offline)
    }

    @Test func emptyBucketThrowsRateLimitedWithoutAnyRequest() async throws {
        let now = ContinuousClock.now
        let bucket = TokenBucket(capacity: 1, refillPer: .seconds(60), now: { now })
        _ = await bucket.take()

        let (client, transport) = Self.client(replies: [], bucket: bucket)
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "nutella")
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(60)))
        #expect(await transport.requests.isEmpty)
    }
}
