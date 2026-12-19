import Foundation
import MealAssistant

final class FakeCredentialSource: BridgeCredentialSource, @unchecked Sendable {
    var storedPassword: String?

    init(storedPassword: String? = "fake-password-in-memory") {
        self.storedPassword = storedPassword
    }

    func password() -> String? {
        storedPassword
    }
}

enum FixtureError: Error {
    case missing(String)
}

func loadAssistantFixture(named name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "assistant") else {
        throw FixtureError.missing(name)
    }
    return try Data(contentsOf: url)
}

struct PortionEntry {
    let foodIndex: Int
    let quantity: Double
    let unit: String
    let grams: Double
    let servingUsed: String?
    let portionAssumed: Bool
    let reason: String

    init(
        foodIndex: Int, quantity: Double, unit: String, grams: Double, servingUsed: String? = nil,
        portionAssumed: Bool = true, reason: String = "una porzione media"
    ) {
        self.foodIndex = foodIndex
        self.quantity = quantity
        self.unit = unit
        self.grams = grams
        self.servingUsed = servingUsed
        self.portionAssumed = portionAssumed
        self.reason = reason
    }

    var json: [String: Any] {
        [
            "foodIndex": foodIndex,
            "quantity": quantity,
            "unit": unit,
            "grams": grams,
            "servingUsed": servingUsed.map { $0 as Any } ?? NSNull(),
            "portionAssumed": portionAssumed,
            "reason": reason,
        ]
    }
}

func portionsAnswer(_ entries: [PortionEntry]) -> [String: Any] {
    ["kind": "portions", "portions": entries.map(\.json)]
}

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
