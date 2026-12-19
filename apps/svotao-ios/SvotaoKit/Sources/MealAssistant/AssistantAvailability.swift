import Foundation

public enum AssistantAvailability: Equatable, Sendable {
    case available
    case off
    case notConfigured

    public static func resolve(
        isSwitchOn: Bool, addressText: String, credentials: any BridgeCredentialSource
    ) -> AssistantAvailability {
        guard isSwitchOn else { return .off }
        guard (try? BridgeAddress.parse(addressText)) != nil else { return .notConfigured }
        guard let password = credentials.password()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !password.isEmpty
        else {
            return .notConfigured
        }
        return .available
    }
}
