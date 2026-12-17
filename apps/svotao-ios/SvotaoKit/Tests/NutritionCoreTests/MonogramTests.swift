import Foundation
import Testing
@testable import NutritionCore

private let italian = Locale(identifier: "it_IT")

private let fixedID = UUID(uuidString: "0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0")!

/// The initial is the first letter, uppercased with the locale, including accented letters.
@Test func accentedLetterIsUppercased() {
    let monogram = Monogram.make(name: "école", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(monogram.initial == "É")
}

/// A name that starts with a digit or emoji uses the first letter that follows.
@Test func leadingNonLettersAreSkipped() {
    #expect(Monogram.make(name: "🍎 Mela", identity: fixedID, paletteCount: 6, locale: italian).initial == "M")
    #expect(Monogram.make(name: "3 uova", identity: fixedID, paletteCount: 6, locale: italian).initial == "U")
    #expect(Monogram.make(name: "  riso", identity: fixedID, paletteCount: 6, locale: italian).initial == "R")
}

/// A name with no letter has no initial, so the app shows the fork-and-knife symbol.
@Test func nameWithoutLetterHasNoInitial() {
    #expect(Monogram.make(name: "", identity: fixedID, paletteCount: 6, locale: italian).initial == nil)
    #expect(Monogram.make(name: "123 🍕", identity: fixedID, paletteCount: 6, locale: italian).initial == nil)
}

/// FNV-1a 64 over the UUID bytes, modulo 6, for the fixed UUID: the value is hard-coded.
@Test func paletteIndexMatchesKnownValue() {
    let monogram = Monogram.make(name: "Mela", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(monogram.paletteIndex == 1)
}

/// The same identity gives the same index, whatever the name.
@Test func sameIdentityGivesSameIndex() {
    let first = Monogram.make(name: "Mela", identity: fixedID, paletteCount: 6, locale: italian)
    let second = Monogram.make(name: "Pera", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(first.paletteIndex == second.paletteIndex)
}

/// The index is always in range for 1,000 random identities.
@Test func paletteIndexIsAlwaysInRange() {
    for _ in 0..<1_000 {
        let monogram = Monogram.make(name: "Food", identity: UUID(), paletteCount: 6, locale: italian)
        #expect((0..<6).contains(monogram.paletteIndex))
    }
}

/// With one colour, every identity maps to index 0.
@Test func singlePaletteEntryAlwaysZero() {
    for _ in 0..<100 {
        #expect(Monogram.make(name: "Food", identity: UUID(), paletteCount: 1, locale: italian).paletteIndex == 0)
    }
}

// `paletteCount` below 1 is a precondition failure; Swift Testing here cannot assert a trap,
// so it is documented in Monogram.swift and not tested.
