import Foundation

/// Food lookup used by the app. The only outbound network interface of Svotao (FR-010, FR-027).
public protocol FoodLookupClient: Sendable {
    /// `nil` means the product is not in Open Food Facts.
    func product(barcode: String) async throws(LookupError) -> RemoteProduct?
    /// Called only when the user submits a search, never per keystroke.
    func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage
    /// False when the client's own search budget is empty; a search is then skipped without a request.
    func hasSearchBudget() async -> Bool
}

extension FoodLookupClient {
    public func hasSearchBudget() async -> Bool { true }
}

public enum LookupError: Error, Equatable {
    case offline
    case timeout
    case rateLimited(retryAfter: Duration)
    case server(Int)
    case decoding
    case invalidBarcode
}

/// Which Open Food Facts servers to use. Debug and tests use staging, release uses production.
public struct OFFConfiguration: Sendable, Equatable {
    public enum Environment: Sendable, Equatable {
        case staging
        case production
    }

    public let environment: Environment
    /// `CFBundleShortVersionString`.
    public let appVersion: String
    /// Build setting `OFF_CONTACT`. Never filled from user data.
    public let contact: String

    public init(environment: Environment, appVersion: String, contact: String) {
        self.environment = environment
        self.appVersion = appVersion
        self.contact = contact
    }

    public var productHost: URL {
        switch environment {
        case .staging: URL(string: "https://world.openfoodfacts.net")!
        case .production: URL(string: "https://world.openfoodfacts.org")!
        }
    }

    public var searchHost: URL { URL(string: "https://search.openfoodfacts.org")! }

    public var userAgent: String { "Svotao/\(appVersion) (\(contact))" }

    /// HTTP basic credentials, sent only to the staging product host.
    var basicAuthorization: String? {
        guard environment == .staging else { return nil }
        return "Basic " + Data("off:off".utf8).base64EncodedString()
    }
}

/// Sends one request and returns the body and the HTTP response. Injected so tests can replace the network.
public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// The default transport: an ephemeral URLSession with no cookies.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 5
        self.session = URLSession(configuration: configuration)
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

/// Open Food Facts client. Product lookups use API v3.6; text search uses search-a-licious,
/// with the legacy `cgi/search.pl` as a fallback when search-a-licious returns a 5xx.
public final class OFFClient: FoodLookupClient {
    static let productFields = [
        "code", "product_name", "product_name_it", "brands", "quantity", "serving_size",
        "serving_quantity", "nutrition_data_per", "nutrition", "food_groups_tags",
    ]
    static let searchFields = [
        "code", "product_name", "product_name_it", "brands", "quantity", "serving_size",
        "serving_quantity", "nutriments", "food_groups_tags",
    ]
    static let searchPageSize = 20
    static let defaultRetryAfter: Duration = .seconds(60)

    private let configuration: OFFConfiguration
    private let transport: any HTTPTransport
    private let productBucket: TokenBucket
    private let searchBucket: TokenBucket

    public init(
        configuration: OFFConfiguration,
        transport: any HTTPTransport = URLSessionTransport(),
        productBucket: TokenBucket = TokenBucket(capacity: 15, refillPer: .seconds(60)),
        searchBucket: TokenBucket = TokenBucket(capacity: 10, refillPer: .seconds(60))
    ) {
        self.configuration = configuration
        self.transport = transport
        self.productBucket = productBucket
        self.searchBucket = searchBucket
    }

    public func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        guard BarcodeValidator.isValid(barcode) else { throw .invalidBarcode }
        if let retryAfter = await productBucket.take() { throw .rateLimited(retryAfter: retryAfter) }

        var components = URLComponents(
            url: configuration.productHost.appendingPathComponent("api/v3.6/product/\(barcode)"),
            resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "fields", value: Self.productFields.joined(separator: ","))]
        let response = try await send(request(for: components.url!))

        switch response.status {
        case 429:
            throw .rateLimited(retryAfter: response.retryAfter)
        case 500...:
            throw .server(response.status)
        case 400..<500:
            // 404 is how OFF reports an unknown barcode. Any other client error is treated the same way.
            return nil
        default:
            do {
                let decoded = try JSONDecoder().decode(OFFProductResponse.self, from: response.data)
                return decoded.found(barcode: barcode)
            } catch {
                throw .decoding
            }
        }
    }

    public func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage {
        if let retryAfter = await searchBucket.take() { throw .rateLimited(retryAfter: retryAfter) }

        let primary = try await send(request(for: searchURL(text: text, page: page)))
        if (500...599).contains(primary.status) {
            // search-a-licious is unavailable: try the legacy endpoint once.
            let fallback = try await send(request(for: legacySearchURL(text: text, page: page)))
            return try parseSearch(fallback, requestedPage: page)
        }
        return try parseSearch(primary, requestedPage: page)
    }

    public func hasSearchBudget() async -> Bool { await searchBucket.hasToken() }

    // MARK: - Helpers

    private func parseSearch(_ response: Response, requestedPage: Int) throws(LookupError) -> RemoteSearchPage {
        switch response.status {
        case 429:
            throw .rateLimited(retryAfter: response.retryAfter)
        case 200..<300:
            do {
                let decoded = try JSONDecoder().decode(OFFSearchResponse.self, from: response.data)
                return decoded.page(requestedPage: requestedPage)
            } catch {
                throw .decoding
            }
        default:
            throw .server(response.status)
        }
    }

    private func searchURL(text: String, page: Int) -> URL {
        var components = URLComponents(
            url: configuration.searchHost.appendingPathComponent("search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langs", value: "it,en"),
            URLQueryItem(name: "page_size", value: String(Self.searchPageSize)),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "fields", value: Self.searchFields.joined(separator: ",")),
        ]
        return components.url!
    }

    private func legacySearchURL(text: String, page: Int) -> URL {
        var components = URLComponents(
            url: configuration.productHost.appendingPathComponent("cgi/search.pl"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "search_terms", value: text),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(Self.searchPageSize)),
            URLQueryItem(name: "fields", value: Self.productFields.joined(separator: ",")),
        ]
        return components.url!
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpShouldHandleCookies = false
        request.setValue(configuration.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let authorization = configuration.basicAuthorization, url.host == configuration.productHost.host {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private struct Response {
        let status: Int
        let data: Data
        let retryAfter: Duration

        var isSuccess: Bool { (200..<300).contains(status) }
    }

    private func send(_ request: URLRequest) async throws(LookupError) -> Response {
        let data: Data
        let urlResponse: URLResponse
        do {
            let result = try await transport.data(for: request)
            data = result.0
            urlResponse = result.1
        } catch let error as URLError {
            switch error.code {
            case .timedOut: throw .timeout
            default: throw .offline
            }
        } catch {
            throw .offline
        }

        guard let http = urlResponse as? HTTPURLResponse else { throw .decoding }
        let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
            .flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .map { Duration.seconds($0) } ?? Self.defaultRetryAfter
        return Response(status: http.statusCode, data: data, retryAfter: retryAfter)
    }
}
