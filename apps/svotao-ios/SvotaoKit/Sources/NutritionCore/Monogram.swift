import Foundation

/// The initial and the stable palette index of a food thumbnail (data-model.md `Monogram`, research R9).
public struct Monogram: Sendable, Equatable {
    /// Size of the palette the app uses (6 system colours).
    public static let defaultPaletteCount = 6

    /// First letter of the name, uppercased with the locale. `nil` means the app shows `fork.knife`.
    public let initial: String?
    /// Always in `0..<paletteCount`.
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

    /// FNV-1a 64-bit over the 16 UUID bytes, modulo `count`. Deterministic across launches,
    /// unlike `hashValue`.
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
