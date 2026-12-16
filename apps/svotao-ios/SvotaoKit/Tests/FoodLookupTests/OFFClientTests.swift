import Foundation
import Testing
@testable import FoodLookup

@Suite("OFF client requests and errors")
struct OFFClientTests {
    static let nutellaBarcode = "3017620422003"

    static func client(
        _ environment: OFFConfiguration.Environment, replies: [MockTransport.Reply], failure: URLError? = nil
    ) -> (OFFClient, MockTransport) {
        let transport = MockTransport(replies: replies, failure: failure)
        let client = OFFClient(
            configuration: OFFConfiguration(environment: environment, appVersion: "0.1.0", contact: "contact-x"),
            transport: transport)
        return (client, transport)
    }

    @Test func productRequestCarriesUserAgentAndNoCookieAndNoAuthOnProduction() async throws {
        let (client, transport) = Self.client(
            .production, replies: [.init(status: 404, body: try offFixture("product-notfound"))])
        #expect(try await client.product(barcode: Self.nutellaBarcode) == nil)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.host == "world.openfoodfacts.org")
        #expect(request.url?.path == "/api/v3.6/product/3017620422003")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Svotao/0.1.0 (contact-x)")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.timeoutInterval == 5)
    }

    @Test func stagingProductRequestUsesBasicAuth() async throws {
        let (client, transport) = Self.client(
            .staging, replies: [.init(status: 404, body: try offFixture("product-notfound"))])
        _ = try await client.product(barcode: Self.nutellaBarcode)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.host == "world.openfoodfacts.net")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic b2ZmOm9mZg==")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Svotao/0.1.0 (contact-x)")
    }

    @Test func searchRequestNeverCarriesAuthButHasUserAgentAndNoCookie() async throws {
        let (client, transport) = Self.client(
            .staging, replies: [.init(status: 200, body: try offFixture("search-page"))])
        _ = try await client.search(text: "pasta", page: 2)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.host == "search.openfoodfacts.org")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Svotao/0.1.0 (contact-x)")

        let components = try #require(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query["q"] == "pasta")
        #expect(query["langs"] == "it,en")
        #expect(query["page_size"] == "20")
        #expect(query["page"] == "2")
        #expect(query["fields"]?.contains("nutriments") == true)
    }

    @Test func productNotFoundReturnsNilOn404AndNoProductObject() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 404, body: try offFixture("product-notfound"))])
        #expect(try await client.product(barcode: Self.nutellaBarcode) == nil)

        let (client2, _) = Self.client(.production, replies: [.init(status: 200, body: Data(#"{"status":0}"#.utf8))])
        #expect(try await client2.product(barcode: Self.nutellaBarcode) == nil)
    }

    @Test func productFoundIsMapped() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 200, body: try offFixture("product-found-nutella"))])
        let product = try #require(try await client.product(barcode: Self.nutellaBarcode))
        #expect(product.name == "Nutella")
        #expect(product.nutrients.kcal == 539)
    }

    @Test func invalidBarcodeIsRejectedBeforeAnyRequest() async throws {
        let (client, transport) = Self.client(.production, replies: [])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(barcode: "3017620422004")
        }
        #expect(thrown == .invalidBarcode)
        #expect(await transport.requests.isEmpty)
    }

    @Test func rateLimitedHeaderBecomesRetryAfter() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 429, body: Data(), headers: ["Retry-After": "12"])])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(barcode: Self.nutellaBarcode)
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(12)))
    }

    @Test func rateLimitedWithoutHeaderDefaultsToSixtySeconds() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 429, body: Data())])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "pasta", page: 1)
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(60)))
    }

    @Test func productServiceUnavailableIsServer503() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 503, body: Data())])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(barcode: Self.nutellaBarcode)
        }
        #expect(thrown == .server(503))
    }

    @Test func searchFallsBackOnceToLegacyEndpointWhenSearchIsDown() async throws {
        let legacy = #"{"products":[{"code":"0021511497271","product_name":"Pasta","nutriments":{"energy-kcal_100g":357,"fat_100g":1.8,"carbohydrates_100g":75,"proteins_100g":10.7}}],"count":1,"page":1,"page_count":1}"#
        let (client, transport) = Self.client(.production, replies: [
            .init(status: 503, body: Data()),
            .init(status: 200, body: Data(legacy.utf8)),
        ])
        let page = try await client.search(text: "pasta", page: 1)

        #expect(page.items.map(\.name) == ["Pasta"])
        #expect(page.totalCount == 1)
        let requests = await transport.requests
        #expect(requests.count == 2)
        #expect(requests[1].url?.path == "/cgi/search.pl")
        #expect(requests[1].url?.host == "world.openfoodfacts.org")
        #expect(requests[1].value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func searchFailingTwiceReportsServer503() async throws {
        let (client, _) = Self.client(.production, replies: [.init(status: 503, body: Data()), .init(status: 503, body: Data())])
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "pasta", page: 1)
        }
        #expect(thrown == .server(503))
    }

    @Test func timeoutMapsToTimeout() async throws {
        let (client, _) = Self.client(.production, replies: [], failure: URLError(.timedOut))
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(barcode: Self.nutellaBarcode)
        }
        #expect(thrown == .timeout)
    }

    @Test func noConnectivityMapsToOffline() async throws {
        let (client, _) = Self.client(.production, replies: [], failure: URLError(.notConnectedToInternet))
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "pasta", page: 1)
        }
        #expect(thrown == .offline)
    }
}
