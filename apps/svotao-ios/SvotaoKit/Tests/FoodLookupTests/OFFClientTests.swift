import Foundation
import Testing
@testable import FoodLookup

enum OFFRequestKind: Sendable {
    case product(barcode: String)
    case search
}

typealias OFFShapeCase = (environment: OFFConfiguration.Environment, kind: OFFRequestKind, reply: HTTPReplySpec,
    expectedHost: String, expectedPath: String?, expectedAuthorization: String?
)
typealias OFFOutcomeCase = (reply: HTTPReplySpec, expectedName: String?, expectedKcal: Double?)
typealias OFFErrorCase = (kind: OFFRequestKind, replies: [HTTPReplySpec], failure: URLError?, expected: LookupError, expectedRequests: Int)

@Suite("OFF client requests and errors")
struct OFFClientTests {
    static let nutellaBarcode = "3017620422003"
    static let notFound = HTTPReplySpec(status: 404, body: .fixture("product-notfound"))
    static let serverError = HTTPReplySpec(status: 503, body: .empty)
    static let rateLimited = HTTPReplySpec(status: 429, body: .empty)

    static let shapeCases: [Row<OFFShapeCase>] = [
        .init("production product request uses no auth",
              (.production, .product(barcode: nutellaBarcode), notFound, "world.openfoodfacts.org", "/api/v3.6/product/3017620422003", nil)),
        .init("staging product request uses basic auth",
              (.staging, .product(barcode: nutellaBarcode), notFound, "world.openfoodfacts.net", "/api/v3.6/product/3017620422003", "Basic b2ZmOm9mZg==")),
        .init("search request never carries auth",
              (.staging, .search, HTTPReplySpec(status: 200, body: .fixture("search-page")), "search.openfoodfacts.org", nil, nil)),
    ]

    static let productOutcomeCases: [Row<OFFOutcomeCase>] = [
        .init("404 is not found with no product", (notFound, nil, nil)),
        .init("200 without a product object is not found", (HTTPReplySpec(status: 200, body: .text(#"{"status":0}"#)), nil, nil)),
        .init("found product is mapped", (HTTPReplySpec(status: 200, body: .fixture("product-found-nutella")), "Nutella", 539)),
    ]

    static let errorCases: [Row<OFFErrorCase>] = [
        .init("429 Retry-After header becomes retry after",
              (.product(barcode: nutellaBarcode), [HTTPReplySpec(status: 429, body: .empty, headers: ["Retry-After": "12"])], nil,
               .rateLimited(retryAfter: .seconds(12)), 1)),
        .init("429 without header defaults to sixty seconds", (.search, [rateLimited], nil, .rateLimited(retryAfter: .seconds(60)), 1)),
        .init("product service unavailable is server 503", (.product(barcode: nutellaBarcode), [serverError], nil, .server(503), 1)),
        .init("search failing twice reports server 503", (.search, [serverError, serverError], nil, .server(503), 2)),
        .init("timeout maps to timeout", (.product(barcode: nutellaBarcode), [], URLError(.timedOut), .timeout, 1)),
        .init("no connectivity maps to offline", (.search, [], URLError(.notConnectedToInternet), .offline, 1)),
        .init("invalid barcode is rejected before any request", (.product(barcode: "3017620422004"), [], nil, .invalidBarcode, 0)),
    ]

    static func client(_ environment: OFFConfiguration.Environment, replies: [MockTransport.Reply], failure: URLError? = nil
    ) -> (OFFClient, MockTransport) {
        let transport = MockTransport(replies: replies, failure: failure)
        let client = OFFClient(configuration: OFFConfiguration(environment: environment, appVersion: "0.1.0", contact: "contact-x"), transport: transport)
        return (client, transport)
    }

    static func offReplies(_ specs: [HTTPReplySpec]) throws -> [MockTransport.Reply] {
        try specs.map { try httpReply($0, folder: "off") }
    }

    static func run(_ kind: OFFRequestKind, _ client: OFFClient) async throws {
        switch kind {
        case let .product(barcode): _ = try await client.product(barcode: barcode)
        case .search: _ = try await client.search(text: "pasta", page: 1)
        }
    }

    @Test(arguments: shapeCases)
    func requestsCarryUserAgentAndNoCookie(_ testCase: Row<OFFShapeCase>) async throws {
        let (client, transport) = Self.client(testCase.value.environment, replies: try Self.offReplies([testCase.value.reply]))
        try await Self.run(testCase.value.kind, client)
        let request = try #require(await transport.requests.first)
        #expect(request.url?.host == testCase.value.expectedHost)
        #expect(request.value(forHTTPHeaderField: "Authorization") == testCase.value.expectedAuthorization)
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Svotao/0.1.0 (contact-x)")
        #expect(request.timeoutInterval == 5)
        if let expectedPath = testCase.value.expectedPath {
            #expect(request.url?.path == expectedPath)
        }
    }

    @Test func searchQueryCarriesTextLanguagesPageSizeAndFields() async throws {
        let (client, transport) = Self.client(.staging, replies: try Self.offReplies([HTTPReplySpec(status: 200, body: .fixture("search-page"))]))
        _ = try await client.search(text: "pasta", page: 2)
        let query = queryDictionary(await transport.requests.first?.url)
        #expect(query["q"] == "pasta")
        #expect(query["langs"] == "it,en")
        #expect(query["page_size"] == "20")
        #expect(query["page"] == "2")
        #expect(query["fields"]?.contains("nutriments") == true)
    }

    @Test(arguments: productOutcomeCases)
    func productLookupOutcome(_ testCase: Row<OFFOutcomeCase>) async throws {
        let (client, _) = Self.client(.production, replies: try Self.offReplies([testCase.value.reply]))
        let product = try await client.product(barcode: Self.nutellaBarcode)
        #expect(product?.name == testCase.value.expectedName)
        #expect(product?.nutrients.kcal == testCase.value.expectedKcal)
    }

    @Test(arguments: errorCases)
    func failuresMapToLookupErrors(_ testCase: Row<OFFErrorCase>) async throws {
        let (client, transport) = Self.client(.production, replies: try Self.offReplies(testCase.value.replies), failure: testCase.value.failure)
        let thrown = await #expect(throws: LookupError.self) {
            try await Self.run(testCase.value.kind, client)
        }
        #expect(thrown == testCase.value.expected)
        #expect(await transport.requests.count == testCase.value.expectedRequests)
    }

    @Test func searchFallsBackOnceToLegacyEndpointWhenSearchIsDown() async throws {
        let (client, transport) = Self.client(.production, replies: try Self.offReplies([Self.serverError,
            HTTPReplySpec(status: 200, body: .fixture("search-legacy")),
        ]))
        let page = try await client.search(text: "pasta", page: 1)
        #expect(page.items.map(\.name) == ["Pasta"])
        #expect(page.totalCount == 1)
        let requests = await transport.requests
        #expect(requests.count == 2)
        #expect(requests[1].url?.path == "/cgi/search.pl")
        #expect(requests[1].url?.host == "world.openfoodfacts.org")
        #expect(requests[1].value(forHTTPHeaderField: "Cookie") == nil)
    }
}
