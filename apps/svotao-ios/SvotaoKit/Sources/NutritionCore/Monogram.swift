import Foundation

public struct Monogram: Sendable, Equatable {
    public static let defaultPaletteCount = 6

    public let initial: String?
    public let paletteIndex: Int

    public static func make(
        name: String, identity: UUID, paletteCount: Int, locale: Locale
    ) -> Monogram {
        precondition(paletteCount >= 1, "Monogram.make needs at least one palette colour")
        let initial = name.first(where: \.isLetter).map { String($0).uppercased(with: locale) }
        return Monogram(
            initial: initial,
            paletteIndex: fnv1aIndex(identity: identity, count: paletteCount))
    }

    private static func fnv1aIndex(identity: UUID, count: Int) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        withUnsafeBytes(of: identity.uuid) { bytes in
            for byte in bytes {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01B3
            }
        }
        return Int(hash % UInt64(count))
    }
}
