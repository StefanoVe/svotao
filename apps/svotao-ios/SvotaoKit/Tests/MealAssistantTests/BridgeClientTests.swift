import Foundation
import MealAssistant
import Testing

struct ChatMappingCase: Sendable, CustomTestStringConvertible {
    let name: String
    let step: StubBridgeTransport.Step
    let expected: Result<String, BridgeError>

    var testDescription: String { name }
}

private let validAnswerBody = Data(#"{"text":"{\"kind\":\"none\"}","is_error":false,"cost_usd":0.01,"usage":{"input_tokens":3},"duration_ms":120,"session_id":"s-1"}"#.utf8)

private let chatMappingCases: [ChatMappingCase] = [
    ChatMappingCase(name: "200 valid answer", step: .respond(status: 200, body: validAnswerBody), expected: .success(#"{"kind":"none"}"#)),
    ChatMappingCase(name: "200 is_error true with text", step: .respond(status: 200, body: Data(#"{"text":"boom","is_error":true}"#.utf8)), expected: .failure(.failed)),
    ChatMappingCase(name: "200 is_error true without text", step: .respond(status: 200, body: Data(#"{"is_error":true}"#.utf8)), expected: .failure(.failed)),
    ChatMappingCase(name: "200 body is prose", step: .respond(status: 200, body: Data("Sorry, I cannot help.".utf8)), expected: .failure(.failed)),
    ChatMappingCase(name: "200 missing is_error", step: .respond(status: 200, body: Data(#"{"text":"{}"}"#.utf8)), expected: .failure(.failed)),
    ChatMappingCase(name: "200 missing text", step: .respond(status: 200, body: Data(#"{"is_error":false}"#.utf8)), expected: .failure(.failed)),
    ChatMappingCase(name: "401", step: .respond(status: 401, body: Data()), expected: .failure(.unauthorized)),
    ChatMappingCase(name: "400", step: .respond(status: 400, body: Data()), expected: .failure(.failed)),
    ChatMappingCase(name: "500", step: .respond(status: 500, body: Data()), expected: .failure(.failed)),
    ChatMappingCase(name: "502", step: .respond(status: 502, body: Data()), expected: .failure(.failed)),
    ChatMappingCase(name: "302 redirect is refused", step: .respond(status: 302, body: Data(), headers: ["Location": "http://elsewhere.example/chat"]), expected: .failure(.failed)),
    ChatMappingCase(name: "transport timeout", step: .fail(.timedOut), expected: .failure(.unreachable)),
    ChatMappingCase(name: "cannot connect", step: .fail(.cannotConnectToHost), expected: .failure(.unreachable)),
    ChatMappingCase(name: "cannot find host", step: .fail(.cannotFindHost), expected: .failure(.unreachable)),
    ChatMappingCase(name: "connection lost", step: .fail(.networkConnectionLost), expected: .failure(.unreachable)),
    ChatMappingCase(name: "device offline", step: .fail(.notConnectedToInternet), expected: .failure(.unreachable)),
    ChatMappingCase(name: "other transport error", step: .fail(.badURL), expected: .failure(.failed)),
]

@Suite struct BridgeClientTests {
    private let address = try! BridgeAddress.parse("https://bridge.example")
    private let request = BridgeChatRequest(
        system: "Answer with one JSON object.", prompt: #"{"task":"interpret","text":"una mela"}"#,
        model: .haiku, image: nil)

    private func makeClient(
        transport: StubBridgeTransport, clock: TestClock, password: String? = "fake-password-in-memory"
    ) -> BridgeClient {
        BridgeClient(
            address: address, transport: transport,
            credentials: FakeCredentialSource(storedPassword: password), clock: clock)
    }

    private func outcome(of mapping: ChatMappingCase) async -> Result<String, BridgeError> {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(mapping.step, forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)
        do {
            return .success(try await client.chat(request, budget: .seconds(60)))
        } catch {
            return .failure(error)
        }
    }

    @Test(arguments: chatMappingCases)
    func chatMapsEveryObservedResponse(mapping: ChatMappingCase) async {
        #expect(await outcome(of: mapping) == mapping.expected)
    }

    @Test func offlineDeviceFailsAtOnceWithoutWaitingForTimeout() async {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.fail(.notConnectedToInternet), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)
        await #expect(throws: BridgeError.unreachable) {
            try await client.chat(request, budget: .seconds(60))
        }
        #expect(clock.pendingSleepCount == 0)
    }

    @Test func missingPasswordFailsAsUnauthorizedWithoutCalling() async {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        let client = makeClient(transport: transport, clock: clock, password: "   ")
        await #expect(throws: BridgeError.unauthorized) {
            try await client.chat(request, budget: .seconds(60))
        }
        #expect(await transport.requests.isEmpty)
    }

    @Test func authorizationHeaderIsSentOnChatAndAuthStatusOnly() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody), forPath: "/chat")
        await transport.enqueue(.respond(status: 200, body: Data(#"{"loggedIn":true}"#.utf8)), forPath: "/auth/status")
        await transport.enqueue(.respond(status: 200, body: Data(#"{"ok":true}"#.utf8)), forPath: "/health")
        let client = makeClient(transport: transport, clock: clock)

        _ = try await client.chat(request, budget: .seconds(60))
        try await client.authStatus()
        try await client.health()

        let requests = await transport.requests
        #expect(requests.count == 3)
        #expect(requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer fake-password-in-memory")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer fake-password-in-memory")
        #expect(requests[2].value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func chatBodyCarriesOnlyTheFixedFields() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)

        _ = try await client.chat(request, budget: .seconds(60))

        let body = try jsonObject(of: await transport.requests[0])
        #expect(Set(body.keys) == ["prompt", "system", "model", "effort"])
        #expect(body["prompt"] as? String == request.prompt)
        #expect(body["system"] as? String == request.system)
        #expect(body["model"] as? String == "haiku")
        #expect(body["effort"] as? String == "low")
        #expect(body["session_id"] == nil)
        #expect(body["stream"] == nil)
    }

    @Test func imageIsSentAsOneBase64JPEGItem() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let photoRequest = BridgeChatRequest(
            system: "describe", prompt: #"{"task":"describe","note":""}"#, model: .sonnet,
            image: BridgeImage(jpeg: jpeg))

        _ = try await client.chat(photoRequest, budget: .seconds(60))

        let body = try jsonObject(of: await transport.requests[0])
        #expect(Set(body.keys) == ["prompt", "system", "model", "effort", "images"])
        #expect(body["model"] as? String == "sonnet")
        let images = try #require(body["images"] as? [[String: Any]])
        #expect(images.count == 1)
        #expect(Set(images[0].keys) == ["data", "media_type"])
        #expect(images[0]["data"] as? String == jpeg.base64EncodedString())
        #expect(images[0]["media_type"] as? String == "image/jpeg")
    }

    @Test func healthAcceptsOnlyOkTrue() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: Data(#"{"ok":true}"#.utf8)), forPath: "/health")
        await transport.enqueue(.respond(status: 200, body: Data(#"{"ok":false}"#.utf8)), forPath: "/health")
        await transport.enqueue(.respond(status: 500, body: Data()), forPath: "/health")
        await transport.enqueue(.fail(.timedOut), forPath: "/health")
        let client = makeClient(transport: transport, clock: clock)

        try await client.health()
        await #expect(throws: BridgeError.unreachable) { try await client.health() }
        await #expect(throws: BridgeError.unreachable) { try await client.health() }
        await #expect(throws: BridgeError.unreachable) { try await client.health() }
    }

    @Test func authStatusMapsStatusCodes() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: Data(#"{"loggedIn":true}"#.utf8)), forPath: "/auth/status")
        await transport.enqueue(.respond(status: 401, body: Data()), forPath: "/auth/status")
        await transport.enqueue(.respond(status: 500, body: Data()), forPath: "/auth/status")
        await transport.enqueue(.fail(.cannotConnectToHost), forPath: "/auth/status")
        let client = makeClient(transport: transport, clock: clock)

        try await client.authStatus()
        await #expect(throws: BridgeError.unauthorized) { try await client.authStatus() }
        await #expect(throws: BridgeError.failed) { try await client.authStatus() }
        await #expect(throws: BridgeError.unreachable) { try await client.authStatus() }
    }

    @Test func textCallTimesOutAfterTwentySeconds() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody, delay: .seconds(19)), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)

        let task = Task { try await client.chat(request, budget: .seconds(60)) }
        await clock.waitUntilSleeping(count: 2)
        clock.advance(by: .seconds(19))
        let value = try await task.value
        #expect(value == #"{"kind":"none"}"#)

        await transport.enqueue(.respond(status: 200, body: validAnswerBody, delay: .seconds(25)), forPath: "/chat")
        let late = Task { try await client.chat(request, budget: .seconds(60)) }
        await clock.waitUntilSleeping(count: 2)
        clock.advance(by: .seconds(20))
        await #expect(throws: BridgeError.unreachable) { try await late.value }
    }

    @Test func imageCallTimesOutAfterThirtySeconds() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody, delay: .seconds(25)), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)
        let photoRequest = BridgeChatRequest(
            system: "describe", prompt: "{}", model: .sonnet, image: BridgeImage(jpeg: Data([0xFF])))

        let task = Task { try await client.chat(photoRequest, budget: .seconds(60)) }
        await clock.waitUntilSleeping(count: 2)
        clock.advance(by: .seconds(20))
        clock.advance(by: .seconds(5))
        let value = try await task.value
        #expect(value == #"{"kind":"none"}"#)
    }

    @Test func callTimeoutIsCappedByTheRemainingBudget() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody, delay: .seconds(18)), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)

        let task = Task { try await client.chat(request, budget: .seconds(15)) }
        await clock.waitUntilSleeping(count: 2)
        clock.advance(by: .seconds(15))
        await #expect(throws: BridgeError.unreachable) { try await task.value }
    }

    @Test func statusCallsTimeOutAfterTenSeconds() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: Data(#"{"ok":true}"#.utf8), delay: .seconds(11)), forPath: "/health")
        let client = makeClient(transport: transport, clock: clock)

        let task = Task { try await client.health() }
        await clock.waitUntilSleeping(count: 2)
        clock.advance(by: .seconds(10))
        await #expect(throws: BridgeError.unreachable) { try await task.value }
    }

    @Test func cancellationReturnsAtOnce() async throws {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        await transport.enqueue(.respond(status: 200, body: validAnswerBody, delay: .seconds(60)), forPath: "/chat")
        let client = makeClient(transport: transport, clock: clock)

        let task = Task { try await client.chat(request, budget: .seconds(60)) }
        await clock.waitUntilSleeping(count: 2)
        task.cancel()
        await #expect(throws: BridgeError.cancelled) { try await task.value }
    }

    private func jsonObject(of request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }
}
