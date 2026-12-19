import Foundation

public enum BridgeAddressError: Error, Equatable, Sendable {
    case insecureScheme
    case invalid
}

public struct BridgeAddress: Equatable, Sendable {
    public enum Endpoint: Equatable, Sendable {
        case chat
        case health
        case authStatus

        var path: String {
            switch self {
            case .chat: "chat"
            case .health: "health"
            case .authStatus: "auth/status"
            }
        }
    }

    private let base: URL

    private init(base: URL) {
        self.base = base
    }

    public static func parse(_ raw: String) throws(BridgeAddressError) -> BridgeAddress {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var components = URLComponents(string: trimmed) else {
            throw .invalid
        }
        guard components.scheme?.lowercased() == "https" else {
            throw .insecureScheme
        }
        guard let host = components.host, !host.isEmpty else {
            throw .invalid
        }
        guard components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil
        else {
            throw .invalid
        }
        components.scheme = "https"
        components.path = trimmedTrailingSlashes(components.path)
        guard let base = components.url else {
            throw .invalid
        }
        return BridgeAddress(base: base)
    }

    public func url(for endpoint: Endpoint) -> URL {
        base.appending(path: endpoint.path)
    }

    private static func trimmedTrailingSlashes(_ path: String) -> String {
        var result = path
        while result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }
}
