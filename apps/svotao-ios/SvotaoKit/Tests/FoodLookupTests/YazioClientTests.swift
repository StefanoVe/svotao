import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

typealias YazioBarcodeCase = (replies: [HTTPReplySpec], expectedName: String?, expectedProductId: String?, expectedRequests: Int)
typealias YazioErrorCase = (
    operation: YazioOperation, reply: HTTPReplySpec?, failure: URLError?, bucketDrained: Bool, expected: LookupError, expectedRequests: Int
)

enum YazioOperation: Sendable {
    case search
    case product
}

@Suite("YAZIO client: decoding, mapping, requests and errors")
struct YazioClientTests {
    static let nutellaBarcode = "3017620422003"
    static let nutellaProductId = "fd2a18dd-dd38-4f77-a771-41abc6e5f397"
    static let italian = Locale(identifier: "it_IT")
    static let searchEAN = HTTPReplySpec(status: 200, body: .fixture("search-ean-3017620422003"))
    static let nutellaDetail = HTTPReplySpec(status: 200, body: .fixture("detail-3017620422003"))
    static let otherDetail = HTTPReplySpec(status: 200, body: .fixture("detail-8000500310427"))
    static let deletedDetail = HTTPReplySpec(status: 200, body: .fixture("detail-deleted"))
    static let notFound = HTTPReplySpec(status: 404, body: .empty)

    static let barcodeCases: [Row<YazioBarcodeCase>] = [
        .init("barcode found from search then detail", ([searchEAN, nutellaDetail], "Nutella", nutellaProductId, 2)),
        .init("barcode absent from every EAN returns nil after at most three details", ([searchEAN, otherDetail, otherDetail, otherDetail], nil, nil, 4)),
        .init("deleted or missing details do not confirm the barcode", ([searchEAN, deletedDetail, notFound, notFound], nil, nil, 4)),
        .init("barcode with no hits makes no detail call", ([HTTPReplySpec(status: 200, body: .text("[]"))], nil, nil, 1)),
    ]

    static let errorCases: [Row<YazioErrorCase>] = [
        .init("400 is a decoding error", (.search, HTTPReplySpec(status: 400, body: .fixture("error-400-missing-sex")), nil, false, .decoding, 1)),
        .init("unexpected JSON on 200 is a decoding error", (.search, HTTPReplySpec(status: 200, body: .text("<html>")), nil, false, .decoding, 1)),
        .init("429 uses the Retry-After header",
              (.search, HTTPReplySpec(status: 429, body: .empty, headers: ["Retry-After": "7"]), nil, false, .rateLimited(retryAfter: .seconds(7)), 1)),
        .init("429 without a header waits sixty seconds",
              (.product, HTTPReplySpec(status: 429, body: .empty), nil, false, .rateLimited(retryAfter: .seconds(60)), 1)),
        .init("503 is a server error with its status", (.search, HTTPReplySpec(status: 503, body: .empty), nil, false, .server(503), 1)),
        .init("timeout maps to timeout", (.search, nil, URLError(.timedOut), false, .timeout, 1)),
        .init("no network maps to offline", (.search, nil, URLError(.notConnectedToInternet), false, .offline, 1)),
        .init("empty bucket is rate limited without any request", (.search, nil, nil, true, .rateLimited(retryAfter: .seconds(60)), 0)),
    ]

    static func client(replies: [MockTransport.Reply], failure: URLError? = nil, bucket: TokenBucket? = nil
    ) -> (YazioClient, MockTransport) {
        let transport = MockTransport(replies: replies, failure: failure)
        let client = YazioClient(appVersion: "0.1.0", locale: italian, transport: transport,
            bucket: bucket ?? TokenBucket(capacity: 30, refillPer: .seconds(60)))
        return (client, transport)
    }

    static func ok(_ name: String) throws -> MockTransport.Reply {
        .init(status: 200, body: try fixtureData(name, in: "yazio-api"))
    }

    static func yazioReplies(_ specs: [HTTPReplySpec]) throws -> [MockTransport.Reply] {
        try specs.map { try httpReply($0, folder: "yazio-api") }
    }

    static func close(_ values: [Double?], _ expected: [Double]) -> Bool {
        values.map { $0 ?? .nan }.elementsEqual(expected) { abs($0 - $1) < 1e-9 }
    }

    static func run(_ operation: YazioOperation, _ client: YazioClient) async throws {
        switch operation {
        case .search: _ = try await client.search(text: "nutella")
        case .product: _ = try await client.product(id: nutellaProductId)
        }
    }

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
        #expect(Self.close([first.nutrients.kcal, first.nutrients.fat, first.nutrients.carbs, first.nutrients.protein], [539, 30.9, 57.5, 6.3]))
        #expect(first.nutrients.sugars == nil)
        #expect(first.servings == [Serving(label: "porzione spalmata", grams: 15)])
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
        let (client, _) = Self.client(replies: [try Self.ok("search-odd-hits")])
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

    @Test func detailMapsAllEightNutrientsServingsAndSource() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("detail-3017620422003")])
        let product = try await client.product(id: Self.nutellaProductId)
        #expect(try ProductSnapshot(product) == expectedSnapshot("detail-3017620422003.expected", in: "yazio-api"))
        #expect(product.source == .yazio)
        #expect(product.secondarySource == nil)
        #expect(product.sourceProductId == Self.nutellaProductId)
        #expect(product.servings == [Serving(label: "porzione", grams: 10)])
        #expect(product.servingGrams == 10)
        #expect(product.eans == ["3017620422003"])
    }

    @Test func detailOfBiscuitsDecodesFiberAndPieceServing() async throws {
        let (client, _) = Self.client(replies: [try Self.ok("detail-8000500310427")])
        let product = try await client.product(id: "d38e028c-c57c-4a80-861a-967d7d5d3ca2")
        #expect(product.name == "Nutella biscuits")
        #expect(Self.close([product.nutrients.kcal, product.nutrients.saturatedFat, product.nutrients.sugars, product.nutrients.fiber,
                            product.nutrients.salt], [515, 11.5, 35.8, 2, 0.56]))
        #expect(product.servings == [Serving(label: "pezzo", grams: 13.8)])
    }

    @Test(arguments: barcodeCases)
    func barcodeLookupFollowsSearchThenDetail(_ testCase: Row<YazioBarcodeCase>) async throws {
        let (client, transport) = Self.client(replies: try Self.yazioReplies(testCase.value.replies))
        let product = try await client.product(barcode: Self.nutellaBarcode)
        #expect(product?.name == testCase.value.expectedName)
        #expect(product?.sourceProductId == testCase.value.expectedProductId)
        #expect(await transport.requests.count == testCase.value.expectedRequests)
    }

    @Test func everyRequestSendsSexMaleAndNoAuthorizationOrYazioHeaders() async throws {
        let (client, transport) = Self.client(replies: [try Self.ok("search-ean-3017620422003"), try Self.ok("detail-3017620422003"),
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
        let query = queryDictionary(search)
        #expect(search.path == "/v22/products/search")
        #expect(query["query"] == Self.nutellaBarcode)
        #expect(query["countries"] == "IT")
        #expect(query["locales"] == "it_IT")
        #expect(requests[1].url?.path == "/v22/products/\(Self.nutellaProductId)")
        #expect(URLComponents(url: requests[1].url!, resolvingAgainstBaseURL: false)?.queryItems == nil)
    }

    @Test(arguments: errorCases)
    func failuresMapToLookupErrors(_ testCase: Row<YazioErrorCase>) async throws {
        let bucket = TokenBucket(capacity: 1, refillPer: .seconds(60), now: { ContinuousClock.now })
        if testCase.value.bucketDrained { _ = await bucket.take() }
        let replies = try testCase.value.reply.map { [try httpReply($0, folder: "yazio-api")] } ?? []
        let (client, transport) = Self.client(replies: replies, failure: testCase.value.failure, bucket: bucket)
        let thrown = await #expect(throws: LookupError.self) {
            try await Self.run(testCase.value.operation, client)
        }
        #expect(thrown == testCase.value.expected)
        #expect(await transport.requests.count == testCase.value.expectedRequests)
    }
}
