import Foundation
import NutritionCore

/// The YAZIO catalogue as the search engine and the barcode lookup see it.
public protocol YazioLookup: Sendable {
    /// Text search. One page only: the API has no paging.
    func search(text: String) async throws(LookupError) -> [SearchCandidate]
    /// Full product, with eans, servings and all nutrients.
    func product(id: String) async throws(LookupError) -> RemoteProduct
    /// Barcode: search by EAN, then confirm through the detail's `eans` (at most 3 detail calls).
    func product(barcode: String) async throws(LookupError) -> RemoteProduct?
    /// False when the client's own request budget is empty.
    func hasSearchBudget() async -> Bool
}

extension YazioLookup {
    public func hasSearchBudget() async -> Bool { true }
}

/// YAZIO client (unofficial API `yzapi.yazio.com/v22`). No token, no cookies, no YAZIO headers.
public final class YazioClient: YazioLookup {
    static let base = URL(string: "https://yzapi.yazio.com/v22")!
    /// Fixed value. YAZIO requires `sex`, but the profile value is never sent (FR-010).
    static let sex = "male"
    static let fallbackCountry = "IT"
    static let fallbackLocale = "it_IT"
    static let barcodeDetailLimit = 3
    static let defaultRetryAfter: Duration = .seconds(60)

    private let appVersion: String
    private let locale: Locale
    private let transport: any HTTPTransport
    private let bucket: TokenBucket

    public init(
        appVersion: String,
        locale: Locale = .current,
        transport: any HTTPTransport = URLSessionTransport(),
        bucket: TokenBucket = TokenBucket(capacity: 30, refillPer: .seconds(60))
    ) {
        self.appVersion = appVersion
        self.locale = locale
        self.transport = transport
        self.bucket = bucket
    }

    public func search(text: String) async throws(LookupError) -> [SearchCandidate] {
        let response = try await get(searchURL(text: text))
        let hits = try decode(LossyArray<YazioSearchHit>.self, from: try body(response))
        return hits.elements.compactMap { $0.candidate() }
    }

    public func product(id: String) async throws(LookupError) -> RemoteProduct {
        guard let detail = try await detail(id: id) else { throw .server(404) }
        return detail.remoteProduct(productId: id, barcode: "")
    }

    public func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        guard BarcodeValidator.isValid(barcode) else { throw .invalidBarcode }
        let hits = try await search(text: barcode)
        // Score order; ties keep the order the API returned them in.
        let ranked = hits.enumerated()
            .sorted { lhs, rhs in
                lhs.element.rankScore != rhs.element.rankScore
                    ? lhs.element.rankScore > rhs.element.rankScore
                    : lhs.offset < rhs.offset
            }
            .map(\.element)

        for hit in ranked.prefix(Self.barcodeDetailLimit) {
            guard let detail = try await detail(id: hit.productId) else { continue }
            if detail.eans?.contains(barcode) == true {
                return detail.remoteProduct(productId: hit.productId, barcode: barcode)
            }
        }
        return nil
    }

    public func hasSearchBudget() async -> Bool { await bucket.hasToken() }

    // MARK: - Requests

    /// The detail, or nil when YAZIO reports it as not found (404) or deleted.
    private func detail(id: String) async throws(LookupError) -> YazioProductDetail? {
        let response = try await get(detailURL(id: id))
        if response.status == 404 { return nil }
        let detail = try decode(YazioProductDetail.self, from: try body(response))
        return detail.isDeleted == true ? nil : detail
    }

    private var regionParameters: (countries: String, locales: String) {
        guard let region = locale.region?.identifier,
              let language = locale.language.languageCode?.identifier
        else {
            return (Self.fallbackCountry, Self.fallbackLocale)
        }
        return (region, "\(language)_\(region)")
    }

    private func searchURL(text: String) -> URL {
        let region = regionParameters
        var components = URLComponents(
            url: Self.base.appendingPathComponent("products/search"), resolvingAgainstBaseURL: false)!
        components.percentEncodedQueryItems = [
            URLQueryItem(name: "query", value: Self.encode(text)),
            URLQueryItem(name: "sex", value: Self.sex),
            URLQueryItem(name: "countries", value: Self.encode(region.countries)),
            URLQueryItem(name: "locales", value: Self.encode(region.locales)),
        ]
        return components.url!
    }

    private func detailURL(id: String) -> URL {
        Self.base.appendingPathComponent("products").appendingPathComponent(id)
    }

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Svotao/\(appVersion) (iOS)", forHTTPHeaderField: "User-Agent")
        return request
    }

    // MARK: - Transport and errors

    private struct Response {
        let status: Int
        let data: Data
        let retryAfter: Duration
    }

    /// Takes one token from the client bucket, then sends the request.
    private func get(_ url: URL) async throws(LookupError) -> Response {
        if let retryAfter = await bucket.take() { throw .rateLimited(retryAfter: retryAfter) }
        return try await send(request(for: url))
    }

    /// The body of a 2xx response. Other statuses map to the contract's error table.
    private func body(_ response: Response) throws(LookupError) -> Data {
        switch response.status {
        case 200..<300: response.data
        case 400: throw .decoding
        case 429: throw .rateLimited(retryAfter: response.retryAfter)
        default: throw .server(response.status)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws(LookupError) -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw .decoding
        }
    }

    private func send(_ request: URLRequest) async throws(LookupError) -> Response {
        let data: Data
        let urlResponse: URLResponse
        do {
            (data, urlResponse) = try await transport.data(for: request)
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
