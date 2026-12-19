public protocol BridgeCredentialSource: Sendable {
    func password() -> String?
}
