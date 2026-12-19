import Foundation

public enum BridgeError: Error, Equatable, Sendable {
    case unreachable
    case unauthorized
    case failed
    case cancelled
}

public enum BridgeModel: String, Equatable, Sendable {
    case haiku
    case sonnet
}

public struct BridgeImage: Equatable, Sendable {
    public let jpeg: Data

    public init(jpeg: Data) {
        self.jpeg = jpeg
    }
}

public struct BridgeChatRequest: Equatable, Sendable {
    public let system: String
    public let prompt: String
    public let model: BridgeModel
    public let image: BridgeImage?

    public init(system: String, prompt: String, model: BridgeModel, image: BridgeImage?) {
        self.system = system
        self.prompt = prompt
        self.model = model
        self.image = image
    }
}

public struct BridgeHTTPResponse: Equatable, Sendable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(statusCode: Int, headers: [String: String], body: Data) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }
}

public protocol BridgeTransport: Sendable {
    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse
}

public struct BridgeClient: Sendable {
    public static let textTimeout: Duration = .seconds(20)
    public static let imageTimeout: Duration = .seconds(30)
    public static let statusTimeout: Duration = .seconds(10)

    private let address: BridgeAddress
    private let transport: any BridgeTransport
    private let credentials: any BridgeCredentialSource
    private let clock: any Clock<Duration>

    public init(
        address: BridgeAddress, transport: any BridgeTransport,
        credentials: any BridgeCredentialSource, clock: any Clock<Duration>
    ) {
        self.address = address
        self.transport = transport
        self.credentials = credentials
        self.clock = clock
    }

    public func chat(_ request: BridgeChatRequest, budget: Duration) async throws(BridgeError) -> String {
        let timeout = min(request.image == nil ? Self.textTimeout : Self.imageTimeout, budget)
        let body = try Self.encodeChatBody(request)
        let urlRequest = try makeRequest(
            .chat, method: "POST", body: body, timeout: timeout, authenticated: true)
        let response = try await exchange(urlRequest, timeout: timeout)
        return try Self.chatText(from: response)
    }

    public func health() async throws(BridgeError) {
        let request = try makeRequest(
            .health, method: "GET", body: nil, timeout: Self.statusTimeout, authenticated: false)
        let response = try await exchange(request, timeout: Self.statusTimeout)
        guard response.statusCode == 200,
              let status = try? JSONDecoder().decode(HealthStatus.self, from: response.body),
              status.ok
        else {
            throw .unreachable
        }
    }

    public func authStatus() async throws(BridgeError) {
        let request = try makeRequest(
            .authStatus, method: "GET", body: nil, timeout: Self.statusTimeout, authenticated: true)
        let response = try await exchange(request, timeout: Self.statusTimeout)
        switch response.statusCode {
        case 200:
            guard (try? JSONSerialization.jsonObject(with: response.body)) != nil else { throw .failed }
        case 401:
            throw .unauthorized
        default:
            throw .failed
        }
    }

    private func makeRequest(
        _ endpoint: BridgeAddress.Endpoint, method: String, body: Data?, timeout: Duration, authenticated: Bool
    ) throws(BridgeError) -> URLRequest {
        var request = URLRequest(url: address.url(for: endpoint), timeoutInterval: timeout.timeInterval)
        request.httpMethod = method
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if authenticated {
            request.setValue("Bearer \(try bearerPassword())", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func bearerPassword() throws(BridgeError) -> String {
        guard let password = credentials.password()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !password.isEmpty
        else {
            throw .unauthorized
        }
        return password
    }

    private func exchange(_ request: URLRequest, timeout: Duration) async throws(BridgeError) -> BridgeHTTPResponse {
        guard timeout > .zero else { throw .unreachable }
        let transport = transport
        let clock = clock
        let outcome: Result<BridgeHTTPResponse, any Error> = await withTaskGroup(
            of: Result<BridgeHTTPResponse, any Error>.self
        ) { group in
            group.addTask {
                do {
                    return .success(try await transport.send(request))
                } catch {
                    return .failure(error)
                }
            }
            group.addTask {
                try? await clock.sleep(for: timeout)
                return .failure(BridgeError.unreachable)
            }
            let first = await group.next() ?? .failure(BridgeError.failed)
            group.cancelAll()
            return first
        }
        if Task.isCancelled {
            throw .cancelled
        }
        switch outcome {
        case let .success(response):
            return response
        case let .failure(error):
            throw Self.map(error)
        }
    }

    private static func map(_ error: any Error) -> BridgeError {
        if let bridgeError = error as? BridgeError {
            return bridgeError
        }
        if error is CancellationError {
            return .cancelled
        }
        guard let urlError = error as? URLError else { return .failed }
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
             .networkConnectionLost, .notConnectedToInternet:
            return .unreachable
        default:
            return .failed
        }
    }

    private static func chatText(from response: BridgeHTTPResponse) throws(BridgeError) -> String {
        switch response.statusCode {
        case 200:
            guard let answer = try? JSONDecoder().decode(ChatAnswer.self, from: response.body),
                  !answer.isError
            else {
                throw .failed
            }
            return answer.text
        case 401:
            throw .unauthorized
        default:
            throw .failed
        }
    }

    private static func encodeChatBody(_ request: BridgeChatRequest) throws(BridgeError) -> Data {
        let body = ChatBody(
            prompt: request.prompt, system: request.system, model: request.model.rawValue,
            effort: "low", images: request.image.map { [ImagePart(jpeg: $0.jpeg)] })
        guard let data = try? JSONEncoder().encode(body) else { throw .failed }
        return data
    }
}

private struct HealthStatus: Decodable {
    let ok: Bool
}

private struct ChatAnswer: Decodable {
    let text: String
    let isError: Bool

    enum CodingKeys: String, CodingKey {
        case text
        case isError = "is_error"
    }
}

private struct ChatBody: Encodable {
    let prompt: String
    let system: String
    let model: String
    let effort: String
    let images: [ImagePart]?
}

private struct ImagePart: Encodable {
    let data: String
    let mediaType: String

    init(jpeg: Data) {
        data = jpeg.base64EncodedString()
        mediaType = "image/jpeg"
    }

    enum CodingKeys: String, CodingKey {
        case data
        case mediaType = "media_type"
    }
}

private extension Duration {
    var timeInterval: TimeInterval {
        TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
