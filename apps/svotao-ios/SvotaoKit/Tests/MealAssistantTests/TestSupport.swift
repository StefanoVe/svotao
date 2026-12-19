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
