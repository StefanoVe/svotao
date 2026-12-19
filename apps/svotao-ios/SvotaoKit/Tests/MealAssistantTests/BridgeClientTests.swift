import Foundation
import MealAssistant
import Testing

typealias ChatMappingInput = (step: StubBridgeTransport.Step, expected: Result<String, BridgeError>)
typealias BridgeStatusInput = (kind: BridgeCallKind, step: StubBridgeTransport.Step, expected: BridgeError?)
typealias BridgeTimeoutInput = (kind: BridgeCallKind, delay: Int, budget: Int, advances: [Int], cancel: Bool, expected: BridgeError?)
typealias BridgeContractInput = (
    request: BridgeChatRequest, password: String, expectedError: BridgeError?, expectedKeys: Set<String>, expectedStrings: [String: String],
    expectedImages: [[String: String]]?
)

enum BridgeCallKind: Sendable {
    case text, photo, health, authStatus

    var path: String {
        switch self {
        case .text, .photo: "/chat"
        case .health: "/health"
        case .authStatus: "/auth/status"
        }
    }

    var answerBody: Data {
        switch self {
        case .text, .photo: validAnswerBody
        case .health: Data(#"{"ok":true}"#.utf8)
        case .authStatus: Data(#"{"loggedIn":true}"#.utf8)
        }
    }

    func call(_ client: BridgeClient, budget: Duration) async throws {
        switch self {
        case .text: _ = try await client.chat(bridgeTextRequest, budget: budget)
        case .photo: _ = try await client.chat(bridgePhotoRequest, budget: budget)
        case .health: try await client.health()
        case .authStatus: try await client.authStatus()
        }
    }
}

private let bridgeTextRequest = BridgeChatRequest(
    system: "Answer with one JSON object.", prompt: #"{"task":"interpret","text":"una mela"}"#, model: .haiku, image: nil)
private let bridgePhotoJPEG = Data([0xFF, 0xD8, 0xFF, 0xE0])
private let bridgePhotoRequest = BridgeChatRequest(
    system: "describe", prompt: #"{"task":"describe","note":""}"#, model: .sonnet, image: BridgeImage(jpeg: bridgePhotoJPEG))
private let validAnswerBody = Data(
    (#"{"text":"{\"kind\":\"none\"}","is_error":false,"cost_usd":0.01,"usage":{"input_tokens":3},"#
        + #""duration_ms":120,"session_id":"s-1"}"#).utf8)
private let notFoundBody = Data()
private func status(_ code: Int, _ body: Data = notFoundBody) -> StubBridgeTransport.Step { .respond(status: code, body: body) }
private func json(_ text: String) -> Data { Data(text.utf8) }

private func chat(_ label: String, _ step: StubBridgeTransport.Step, _ expected: Result<String, BridgeError>) -> Row<ChatMappingInput> {
    Row(label, (step, expected))
}

private func bridgeStatus(_ label: String, _ kind: BridgeCallKind, _ step: StubBridgeTransport.Step, _ expected: BridgeError?) -> Row<BridgeStatusInput> {
    Row(label, (kind, step, expected))
}

private func timeout(
    _ label: String, _ kind: BridgeCallKind, delay: Int, budget: Int = 60, advances: [Int] = [], cancel: Bool = false, _ expected: BridgeError?
) -> Row<BridgeTimeoutInput> {
    Row(label, (kind, delay, budget, advances, cancel, expected))
}

private let chatMappingRows: [Row<ChatMappingInput>] = [
    chat("200 valid answer", .respond(status: 200, body: validAnswerBody), .success(#"{"kind":"none"}"#)),
    chat("200 is_error true with text", .respond(status: 200, body: json(#"{"text":"boom","is_error":true}"#)), .failure(.failed)),
    chat("200 is_error true without text", .respond(status: 200, body: json(#"{"is_error":true}"#)), .failure(.failed)),
    chat("200 body is prose", .respond(status: 200, body: json("Sorry, I cannot help.")), .failure(.failed)),
    chat("200 missing is_error", .respond(status: 200, body: json(#"{"text":"{}"}"#)), .failure(.failed)),
    chat("200 missing text", .respond(status: 200, body: json(#"{"is_error":false}"#)), .failure(.failed)),
    chat("401", status(401), .failure(.unauthorized)),
    chat("400", status(400), .failure(.failed)),
    chat("500", status(500), .failure(.failed)),
    chat("502", status(502), .failure(.failed)),
    chat("302 redirect is refused", .respond(status: 302, body: notFoundBody, headers: ["Location": "http://elsewhere.example/chat"]), .failure(.failed)),
    chat("transport timeout", .fail(.timedOut), .failure(.unreachable)),
    chat("cannot connect", .fail(.cannotConnectToHost), .failure(.unreachable)),
    chat("cannot find host", .fail(.cannotFindHost), .failure(.unreachable)),
    chat("connection lost", .fail(.networkConnectionLost), .failure(.unreachable)),
    chat("device offline", .fail(.notConnectedToInternet), .failure(.unreachable)),
    chat("other transport error", .fail(.badURL), .failure(.failed)),
]

private let statusRows: [Row<BridgeStatusInput>] = [
    bridgeStatus("health accepts only ok true", .health, .respond(status: 200, body: json(#"{"ok":true}"#)), nil),
    bridgeStatus("health with ok false is unreachable", .health, .respond(status: 200, body: json(#"{"ok":false}"#)), .unreachable),
    bridgeStatus("health 500 is unreachable", .health, status(500), .unreachable),
    bridgeStatus("health timeout is unreachable", .health, .fail(.timedOut), .unreachable),
    bridgeStatus("auth status logged in is accepted", .authStatus, .respond(status: 200, body: json(#"{"loggedIn":true}"#)), nil),
    bridgeStatus("auth status 401 is unauthorized", .authStatus, status(401), .unauthorized),
    bridgeStatus("auth status 500 is failed", .authStatus, status(500), .failed),
    bridgeStatus("auth status cannot connect is unreachable", .authStatus, .fail(.cannotConnectToHost), .unreachable),
]

private let timeoutRows: [Row<BridgeTimeoutInput>] = [
    timeout("text answer inside the 20 s limit is accepted", .text, delay: 19, advances: [19], nil),
    timeout("text answer after 20 s is unreachable", .text, delay: 25, advances: [20], .unreachable),
    timeout("photo answer inside the 30 s limit is accepted", .photo, delay: 25, advances: [20, 5], nil),
    timeout("the remaining budget caps the call timeout", .text, delay: 18, budget: 15, advances: [15], .unreachable),
    timeout("status call times out after 10 s", .health, delay: 11, advances: [10], .unreachable),
    timeout("cancellation returns at once", .text, delay: 60, cancel: true, .cancelled),
]

private let contractRows: [Row<BridgeContractInput>] = [
    Row(
        "text chat sends only the fixed fields with the haiku model",
        (bridgeTextRequest, "fake-password-in-memory", nil, ["prompt", "system", "model", "effort"],
            ["prompt": #"{"task":"interpret","text":"una mela"}"#, "system": "Answer with one JSON object.", "model": "haiku", "effort": "low"], nil)),
    Row(
        "photo chat sends one base64 JPEG item",
        (bridgePhotoRequest, "fake-password-in-memory", nil, ["prompt", "system", "model", "effort", "images"],
            ["prompt": #"{"task":"describe","note":""}"#, "system": "describe", "model": "sonnet", "effort": "low"],
            [["data": bridgePhotoJPEG.base64EncodedString(), "media_type": "image/jpeg"]])),
    Row(
        "a blank password is unauthorized and nothing is sent",
        (bridgeTextRequest, "   ", .unauthorized, [], [:], nil)),
]

private func chatOutcome(of step: StubBridgeTransport.Step) async -> Result<String, BridgeError> {
    let rig = BridgeRig()
    await rig.transport.enqueue(step, forPath: "/chat")
    do {
        return .success(try await rig.client().chat(bridgeTextRequest, budget: .seconds(60)))
    } catch {
        return .failure(error)
    }
}

private func bridgeFailure(
    _ kind: BridgeCallKind, step: StubBridgeTransport.Step, budget: Int = 60, advances: [Int] = [], cancel: Bool = false
) async -> BridgeError? {
    let rig = BridgeRig()
    await rig.transport.enqueue(step, forPath: kind.path)
    let task = Task { try await kind.call(rig.client(), budget: .seconds(budget)) }
    if cancel || !advances.isEmpty {
        await rig.clock.waitUntilSleeping(count: 2)
    }
    if cancel { task.cancel() }
    for seconds in advances { rig.clock.advance(by: .seconds(seconds)) }
    do {
        try await task.value
        return nil
    } catch {
        return error as? BridgeError
    }
}

private func bridgeBody(of request: URLRequest) -> [String: Any] {
    guard let data = request.httpBody, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    return object
}

private func contractOutcome(of input: BridgeContractInput) async -> (BridgeError?, [String: Any]) {
    let rig = BridgeRig()
    await rig.transport.enqueue(.respond(status: 200, body: validAnswerBody), forPath: "/chat")
    var failure: BridgeError?
    do {
        _ = try await rig.client(password: input.password).chat(input.request, budget: .seconds(60))
    } catch {
        failure = error as? BridgeError
    }
    return (failure, await rig.transport.requests.first.map(bridgeBody(of:)) ?? [:])
}

@Suite struct BridgeClientTests {
    @Test(arguments: chatMappingRows) func chatMapsEveryObservedResponse(row: Row<ChatMappingInput>) async {
        #expect(await chatOutcome(of: row.value.step) == row.value.expected)
    }

    @Test(arguments: statusRows) func statusCallsMapEveryObservedResponse(_ row: Row<BridgeStatusInput>) async {
        #expect(await bridgeFailure(row.value.kind, step: row.value.step) == row.value.expected)
    }

    @Test(arguments: timeoutRows) func callsFinishOrFailWithinTheirLimitsAndCancellation(_ row: Row<BridgeTimeoutInput>) async {
        let step = StubBridgeTransport.Step.respond(status: 200, body: row.value.kind.answerBody, delay: .seconds(row.value.delay))
        #expect(await bridgeFailure(
            row.value.kind, step: step, budget: row.value.budget, advances: row.value.advances, cancel: row.value.cancel) == row.value.expected)
    }

    @Test func offlineDeviceFailsAtOnceWithoutWaitingForTimeout() async {
        let rig = BridgeRig()
        await rig.transport.enqueue(.fail(.notConnectedToInternet), forPath: "/chat")
        let client = rig.client()
        await #expect(throws: BridgeError.unreachable) { try await client.chat(bridgeTextRequest, budget: .seconds(60)) }
        #expect(rig.clock.pendingSleepCount == 0)
    }

    @Test(arguments: contractRows) func chatRequestsCarryTheFixedFieldsAndRefuseABlankPassword(_ row: Row<BridgeContractInput>) async {
        let (failure, body) = await contractOutcome(of: row.value)
        #expect(failure == row.value.expectedError)
        #expect(Set(body.keys) == row.value.expectedKeys)
        #expect(body.compactMapValues { $0 as? String } == row.value.expectedStrings)
        #expect(body["images"] as? [[String: String]] == row.value.expectedImages)
    }

    @Test func authorizationHeaderIsSentOnChatAndAuthStatusOnly() async throws {
        let rig = BridgeRig()
        await rig.transport.enqueue(.respond(status: 200, body: validAnswerBody), forPath: "/chat")
        await rig.transport.enqueue(.respond(status: 200, body: json(#"{"loggedIn":true}"#)), forPath: "/auth/status")
        await rig.transport.enqueue(.respond(status: 200, body: json(#"{"ok":true}"#)), forPath: "/health")
        let client = rig.client()
        _ = try await client.chat(bridgeTextRequest, budget: .seconds(60))
        try await client.authStatus()
        try await client.health()
        let requests = await rig.transport.requests
        #expect(requests.count == 3)
        #expect(requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer fake-password-in-memory")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer fake-password-in-memory")
        #expect(requests[2].value(forHTTPHeaderField: "Authorization") == nil)
    }
}
