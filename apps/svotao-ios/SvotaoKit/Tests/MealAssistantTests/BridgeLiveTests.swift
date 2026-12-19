import CoreGraphics
import Foundation
import ImageIO
import MealAssistant
import Testing
import UniformTypeIdentifiers

private final class RedirectRefusingDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private struct LiveURLSessionTransport: BridgeTransport {
    static let session = URLSession(
        configuration: .ephemeral, delegate: RedirectRefusingDelegate(), delegateQueue: nil)

    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse {
        let (body, response) = try await Self.session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        let headers = http.allHeaderFields.reduce(into: [String: String]()) { result, field in
            if let key = field.key as? String, let value = field.value as? String {
                result[key] = value
            }
        }
        return BridgeHTTPResponse(statusCode: http.statusCode, headers: headers, body: body)
    }
}

private struct EnvironmentPassword: BridgeCredentialSource {
    let value: String

    func password() -> String? {
        value
    }
}

@Suite(
    "Bridge live",
    .enabled(if: ProcessInfo.processInfo.environment["BRIDGE_LIVE_TESTS"] == "1")
)
struct BridgeLiveTests {
    static func makeClient() throws -> BridgeClient {
        let environment = ProcessInfo.processInfo.environment
        let address = try BridgeAddress.parse(try #require(environment["BRIDGE_URL"]))
        let password = try #require(environment["BRIDGE_PASSWORD"])
        return BridgeClient(
            address: address, transport: LiveURLSessionTransport(),
            credentials: EnvironmentPassword(value: password), clock: ContinuousClock())
    }

    static func makeSamplePNG() throws -> Data {
        let side = 64
        let context = try #require(
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.8, green: 0.5, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }

    @Test func healthEndpointReportsOK() async throws {
        try await Self.makeClient().health()
    }

    @Test func authStatusAcceptsTheConfiguredPassword() async throws {
        try await Self.makeClient().authStatus()
    }

    @Test func interpretRoundReturnsAnAnswerThatMatchesTheContract() async throws {
        let text = try await Self.makeClient().chat(
            AssistantPrompts.interpretRequest(text: "una mela"), budget: .seconds(60))
        _ = try AssistantAnswers.interpret(text)
    }

    @Test func describeRoundReturnsAnAnswerThatMatchesTheContract() async throws {
        let photo = try PhotoEncoder.encode(try Self.makeSamplePNG())
        let text = try await Self.makeClient().chat(
            AssistantPrompts.describeRequest(photo: photo, note: nil), budget: .seconds(60))
        _ = try AssistantAnswers.describe(text)
    }
}
