import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

enum StubBody: Sendable {
    case fixture(String)
    case text(String)
    case empty

    func data(in folder: String) throws -> Data {
        switch self {
        case let .fixture(name): try fixtureData(name, in: folder)
        case let .text(text): Data(text.utf8)
        case .empty: Data()
        }
    }
}

struct HTTPReplySpec: Sendable {
    let status: Int
    let body: StubBody
    var headers: [String: String] = [:]
}

func fixtureData(_ name: String, in folder: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: folder))
    return try Data(contentsOf: url)
}

func httpReply(_ spec: HTTPReplySpec, folder: String) throws -> MockTransport.Reply {
    .init(status: spec.status, body: try spec.body.data(in: folder), headers: spec.headers)
}

func queryDictionary(_ url: URL?) -> [String: String] {
    let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
}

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
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
        return (reply.body, response)
    }
}

struct ProductSnapshot: Codable, Equatable {
    let name: String
    let brand: String?
    let barcode: String
    let basis: Basis
    let missingFields: Set<NutrientKey>
    let nutrients: [String: Double]

    init(_ product: RemoteProduct) throws {
        name = product.name
        brand = product.brand
        barcode = product.barcode
        basis = product.basis
        missingFields = product.missingFields
        let values = try JSONDecoder().decode([String: Double].self, from: JSONEncoder().encode(product.nutrients))
        nutrients = values.mapValues { ($0 * 1e6).rounded() / 1e6 }
    }
}

func expectedSnapshot(_ name: String, in folder: String) throws -> ProductSnapshot {
    try JSONDecoder().decode(ProductSnapshot.self, from: fixtureData(name, in: folder))
}
