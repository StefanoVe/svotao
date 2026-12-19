import Foundation

public enum EstimateNaming {
    public static func key(_ name: String) -> String {
        let words = name.lowercased(with: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return words.joined(separator: " ")
    }
}
