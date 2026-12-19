import Foundation
import MealAssistant
import Testing

private func endpoint(_ raw: String, base: String = "https://bridge.example") -> Row<(raw: String, base: String)> {
    Row(raw, (raw, base))
}

private func refusal(_ raw: String, _ expected: BridgeAddressError) -> Row<(raw: String, expected: BridgeAddressError)> {
    Row(raw.isEmpty ? "empty" : raw, (raw, expected))
}

private let endpointRows: [Row<(raw: String, base: String)>] = [
    endpoint("https://bridge.example"),
    endpoint("  https://bridge.example  "),
    endpoint("HTTPS://bridge.example"),
    endpoint("https://bridge.example/"),
    endpoint("https://bridge.example:8443", base: "https://bridge.example:8443"),
    endpoint("https://bridge.example/svotao/", base: "https://bridge.example/svotao"),
    endpoint("https://bridge.example/prefix", base: "https://bridge.example/prefix"),
    endpoint("https://bridge.example/prefix/", base: "https://bridge.example/prefix"),
]

private let rejectionRows: [Row<(raw: String, expected: BridgeAddressError)>] = [
    refusal("http://bridge.example", .insecureScheme),
    refusal("ftp://bridge.example", .insecureScheme),
    refusal("bridge.example", .insecureScheme),
    refusal("wss://bridge.example", .insecureScheme),
    refusal("https://", .invalid),
    refusal("https:///path", .invalid),
    refusal("https://:8443", .invalid),
    refusal("https://user:secret@bridge.example", .invalid),
    refusal("https://user@bridge.example", .invalid),
    refusal("https://bridge.example?token=1", .invalid),
    refusal("https://bridge.example#fragment", .invalid),
    refusal("", .invalid),
    refusal("   ", .invalid),
    refusal("\n\t", .invalid),
]

@Suite struct BridgeAddressTests {
    @Test(arguments: endpointRows)
    func parsedAddressBuildsEveryEndpointURL(_ row: Row<(raw: String, base: String)>) throws {
        let address = try BridgeAddress.parse(row.value.raw)
        #expect(address.url(for: .chat).absoluteString == row.value.base + "/chat")
        #expect(address.url(for: .health).absoluteString == row.value.base + "/health")
        #expect(address.url(for: .authStatus).absoluteString == row.value.base + "/auth/status")
    }

    @Test(arguments: rejectionRows)
    func unsafeOrIncompleteAddressesAreRefused(_ row: Row<(raw: String, expected: BridgeAddressError)>) {
        #expect(throws: row.value.expected) { try BridgeAddress.parse(row.value.raw) }
    }
}
