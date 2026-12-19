import Foundation
import MealAssistant

final class FakeCredentialSource: BridgeCredentialSource, @unchecked Sendable {
    var storedPassword: String?

    init(storedPassword: String? = "fake-password-in-memory") { self.storedPassword = storedPassword }

    func password() -> String? { storedPassword }
}

enum FixtureError: Error {
    case missing(String)
}

func loadAssistantFixture(named name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "assistant") else { throw FixtureError.missing(name) }
    return try Data(contentsOf: url)
}

struct BridgeRig {
    let clock: TestClock
    let transport: StubBridgeTransport

    init() {
        let clock = TestClock()
        self.clock = clock
        transport = StubBridgeTransport(clock: clock)
    }

    func client(password: String? = "fake-password-in-memory", spend: Duration = .zero) -> BridgeClient {
        let address = try! BridgeAddress.parse("https://bridge.example")
        let wire: any BridgeTransport = spend == .zero ? transport : SpendingTransport(inner: transport, clock: clock, spend: spend)
        return BridgeClient(address: address, transport: wire, credentials: FakeCredentialSource(storedPassword: password), clock: clock)
    }
}

struct SpendingTransport: BridgeTransport {
    let inner: StubBridgeTransport
    let clock: TestClock
    let spend: Duration

    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse {
        let response = try await inner.send(request)
        clock.advance(by: spend)
        return response
    }
}

struct PortionEntry {
    var foodIndex = 0, quantity = 1.0, unit = "piece", grams = 300.0
    var servingUsed: String?
    var portionAssumed = true
    var reason = "una porzione media"

    var json: [String: Any] {
        [
            "foodIndex": foodIndex, "quantity": quantity, "unit": unit, "grams": grams,
            "servingUsed": servingUsed.map { $0 as Any } ?? NSNull(), "portionAssumed": portionAssumed, "reason": reason,
        ]
    }
}

func portionsAnswer(_ entries: [PortionEntry]) -> [String: Any] { ["kind": "portions", "portions": entries.map(\.json)] }

func answerPortion(
    _ index: Int, _ quantity: Double, _ unit: String, _ grams: Double, reason: String = "una porzione media",
    served: String? = nil, assumed: Bool = true
) -> PortionEntry { PortionEntry(foodIndex: index, quantity: quantity, unit: unit, grams: grams, servingUsed: served, portionAssumed: assumed, reason: reason) }

extension StubBridgeTransport {
    func portionsCallCount() -> Int {
        requests.filter { request in
            guard
                let body = request.httpBody,
                let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                let prompt = object["prompt"] as? String
            else { return false }
            return prompt.contains("\"task\":\"portions\"")
        }.count
    }
}
