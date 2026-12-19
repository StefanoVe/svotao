import Foundation
import MealAssistant
import Testing

@Suite struct BridgeAddressTests {
    @Test(arguments: [
        "https://bridge.example",
        "  https://bridge.example  ",
        "HTTPS://bridge.example",
        "https://bridge.example/",
    ])
    func acceptsPlainHTTPSHosts(raw: String) throws {
        let address = try BridgeAddress.parse(raw)
        #expect(address.url(for: .chat).absoluteString == "https://bridge.example/chat")
    }

    @Test func acceptsPortAndPathPrefix() throws {
        let withPort = try BridgeAddress.parse("https://bridge.example:8443")
        #expect(withPort.url(for: .health).absoluteString == "https://bridge.example:8443/health")

        let withPath = try BridgeAddress.parse("https://bridge.example/svotao/")
        #expect(withPath.url(for: .chat).absoluteString == "https://bridge.example/svotao/chat")
    }

    @Test(arguments: [
        "http://bridge.example",
        "ftp://bridge.example",
        "bridge.example",
        "wss://bridge.example",
    ])
    func rejectsAnythingButHTTPS(raw: String) {
        #expect(throws: BridgeAddressError.insecureScheme) {
            try BridgeAddress.parse(raw)
        }
    }

    @Test(arguments: [
        "https://",
        "https:///path",
        "https://:8443",
    ])
    func rejectsMissingHost(raw: String) {
        #expect(throws: BridgeAddressError.invalid) {
            try BridgeAddress.parse(raw)
        }
    }

    @Test(arguments: [
        "https://user:secret@bridge.example",
        "https://user@bridge.example",
        "https://bridge.example?token=1",
        "https://bridge.example#fragment",
    ])
    func rejectsUserInfoQueryAndFragment(raw: String) {
        #expect(throws: BridgeAddressError.invalid) {
            try BridgeAddress.parse(raw)
        }
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func rejectsEmptyAndWhitespaceOnly(raw: String) {
        #expect(throws: BridgeAddressError.invalid) {
            try BridgeAddress.parse(raw)
        }
    }

    @Test(arguments: [
        ("https://bridge.example", "https://bridge.example/chat", "https://bridge.example/health", "https://bridge.example/auth/status"),
        ("https://bridge.example/", "https://bridge.example/chat", "https://bridge.example/health", "https://bridge.example/auth/status"),
        ("https://bridge.example/prefix", "https://bridge.example/prefix/chat", "https://bridge.example/prefix/health", "https://bridge.example/prefix/auth/status"),
        ("https://bridge.example/prefix/", "https://bridge.example/prefix/chat", "https://bridge.example/prefix/health", "https://bridge.example/prefix/auth/status"),
    ])
    func buildsEndpointURLs(
        raw: String, chat: String, health: String, authStatus: String
    ) throws {
        let address = try BridgeAddress.parse(raw)
        #expect(address.url(for: .chat).absoluteString == chat)
        #expect(address.url(for: .health).absoluteString == health)
        #expect(address.url(for: .authStatus).absoluteString == authStatus)
    }
}
