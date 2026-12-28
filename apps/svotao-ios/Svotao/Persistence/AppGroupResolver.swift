import Foundation

enum AppGroupResolver {
    static func resolve(configured: String, candidates: [String], hasContainer: (String) -> Bool) -> String {
        let related = candidates.filter { $0 == configured || $0.hasPrefix(configured + ".") }
        let others = candidates.filter { !related.contains($0) }.sorted()
        return ([configured] + related + others).first(where: hasContainer) ?? configured
    }

    static func profileGroups(in profile: Data) -> [String] {
        guard
            let start = profile.range(of: Data("<?xml".utf8)),
            let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex)
        else { return [] }
        let xml = profile.subdata(in: start.lowerBound..<end.upperBound)
        guard
            let plist = try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil) as? [String: Any],
            let entitlements = plist["Entitlements"] as? [String: Any],
            let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups
    }
}
