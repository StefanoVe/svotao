import Foundation
import Testing
@testable import NutritionCore

private let italian = Locale(identifier: "it_IT")

private let fixedID = UUID(uuidString: "0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0")!

@Test func accentedLetterIsUppercased() {
    let monogram = Monogram.make(name: "école", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(monogram.initial == "É")
}

@Test func leadingNonLettersAreSkipped() {
    #expect(Monogram.make(name: "🍎 Mela", identity: fixedID, paletteCount: 6, locale: italian).initial == "M")
    #expect(Monogram.make(name: "3 uova", identity: fixedID, paletteCount: 6, locale: italian).initial == "U")
    #expect(Monogram.make(name: "  riso", identity: fixedID, paletteCount: 6, locale: italian).initial == "R")
}

@Test func nameWithoutLetterHasNoInitial() {
    #expect(Monogram.make(name: "", identity: fixedID, paletteCount: 6, locale: italian).initial == nil)
    #expect(Monogram.make(name: "123 🍕", identity: fixedID, paletteCount: 6, locale: italian).initial == nil)
}

@Test func paletteIndexMatchesKnownValue() {
    let monogram = Monogram.make(name: "Mela", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(monogram.paletteIndex == 1)
}

@Test func sameIdentityGivesSameIndex() {
    let first = Monogram.make(name: "Mela", identity: fixedID, paletteCount: 6, locale: italian)
    let second = Monogram.make(name: "Pera", identity: fixedID, paletteCount: 6, locale: italian)
    #expect(first.paletteIndex == second.paletteIndex)
}

@Test func paletteIndexIsAlwaysInRange() {
    for _ in 0..<1_000 {
        let monogram = Monogram.make(name: "Food", identity: UUID(), paletteCount: 6, locale: italian)
        #expect((0..<6).contains(monogram.paletteIndex))
    }
}

@Test func singlePaletteEntryAlwaysZero() {
    for _ in 0..<100 {
        #expect(Monogram.make(name: "Food", identity: UUID(), paletteCount: 1, locale: italian).paletteIndex == 0)
    }
}
