import Foundation
import Testing
@testable import NutritionCore

private let base = Date(timeIntervalSince1970: 1_800_000_000)

private func item(
    _ id: UUID = UUID(), name: String = "Food", kcal: Double = 100, minute: Int = 0
) -> MealItemInput {
    MealItemInput(identity: id, name: name, kcal: kcal, loggedAt: base.addingTimeInterval(Double(minute) * 60))
}

private func items(count: Int, kcal: Double = 100) -> [MealItemInput] {
    (0..<count).map { item(name: "Food \($0)", kcal: kcal, minute: $0) }
}

@Test func emptySlotHasNoContent() {
    let card = MealCardSummary.make(slot: .lunch, items: [])
    #expect(card.slot == .lunch)
    #expect(card.kcal == 0)
    #expect(card.entryCount == 0)
    #expect(card.distinctFoodCount == 0)
    #expect(card.thumbnails.isEmpty)
    #expect(card.overflowCount == 0)
}

@Test func twoEntriesShowBothWithoutOverflow() {
    let card = MealCardSummary.make(slot: .breakfast, items: items(count: 2, kcal: 150))
    #expect(card.kcal == 300)
    #expect(card.entryCount == 2)
    #expect(card.distinctFoodCount == 2)
    #expect(card.thumbnails.count == 2)
    #expect(card.overflowCount == 0)
}

@Test func threeEntriesFillTheStackWithoutOverflow() {
    let card = MealCardSummary.make(slot: .dinner, items: items(count: 3))
    #expect(card.thumbnails.count == 3)
    #expect(card.entryCount == 3)
    #expect(card.overflowCount == 0)
}

/// 30 entries: 3 thumbnails, "+27", and the kcal is the sum of all entries.
@Test func thirtyEntriesCapThumbnailsAndCountAll() {
    let card = MealCardSummary.make(slot: .snack, items: items(count: 30, kcal: 10.2))
    #expect(card.entryCount == 30)
    #expect(card.distinctFoodCount == 30)
    #expect(card.thumbnails.count == 3)
    #expect(card.overflowCount == 27)
    #expect(card.kcal == 306)
}

/// The kcal is summed first and rounded once: 0.6 + 0.6 = 1.2, which is 1, not 2.
@Test func kcalIsRoundedOnceAfterSumming() {
    let card = MealCardSummary.make(slot: .snack, items: [item(kcal: 0.6), item(kcal: 0.6)])
    #expect(card.kcal == 1)
}

/// Entries of the same food count once for the distinct count and the thumbnails.
@Test func duplicatesOfOneFoodCountOnce() {
    let food = UUID()
    let card = MealCardSummary.make(slot: .lunch, items: [
        item(food, minute: 0), item(food, minute: 5), item(food, minute: 9),
    ])
    #expect(card.entryCount == 3)
    #expect(card.distinctFoodCount == 1)
    #expect(card.thumbnails.count == 1)
    #expect(card.overflowCount == 0)
    #expect(card.kcal == 300)
}

/// Thumbnails follow `loggedAt` order even when the input is out of order.
@Test func thumbnailsFollowLoggedAtOrder() {
    let early = UUID(), middle = UUID(), late = UUID()
    let card = MealCardSummary.make(slot: .lunch, items: [
        item(late, name: "Late", minute: 12),
        item(early, name: "Early", minute: 8),
        item(middle, name: "Middle", minute: 10),
    ])
    #expect(card.thumbnails.map(\.identity) == [early, middle, late])
}

/// Distinct items are taken in first-logged order, so the repeated A does not take a slot.
@Test func thumbnailsSkipRepeatedFoods() {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    let card = MealCardSummary.make(slot: .dinner, items: [
        item(a, minute: 8),
        item(b, minute: 8),
        item(a, minute: 9),
        item(c, minute: 10),
        item(d, minute: 11),
    ])
    #expect(card.thumbnails.map(\.identity) == [a, b, c])
    #expect(card.distinctFoodCount == 4)
    #expect(card.overflowCount == 1)
    #expect(card.entryCount == 5)
}

/// Five distinct foods give "+2"; three give nothing.
@Test func overflowIsDistinctMinusThree() {
    #expect(MealCardSummary.make(slot: .lunch, items: items(count: 5)).overflowCount == 2)
    #expect(MealCardSummary.make(slot: .lunch, items: items(count: 3)).overflowCount == 0)
    #expect(MealCardSummary.make(slot: .lunch, items: items(count: 1)).overflowCount == 0)
}

/// A thumbnail carries the food identity and a monogram from the food name.
@Test func thumbnailCarriesIdentityAndMonogram() {
    let id = UUID()
    let card = MealCardSummary.make(slot: .lunch, items: [item(id, name: "Yogurt", minute: 1)])
    #expect(card.thumbnails.first?.identity == id)
    #expect(card.thumbnails.first?.monogram.initial == "Y")
}

/// The category key is carried into each thumbnail, and is nil when the food has none.
@Test func thumbnailCarriesCategoryKey() {
    let apple = UUID(), unknown = UUID()
    let card = MealCardSummary.make(slot: .lunch, items: [
        MealItemInput(identity: apple, name: "Mela", kcal: 50, loggedAt: base, categoryKey: "food-apple"),
        MealItemInput(identity: unknown, name: "Boh", kcal: 50, loggedAt: base.addingTimeInterval(60)),
    ])
    #expect(card.thumbnails.map(\.categoryKey) == ["food-apple", nil])
}

/// The category key survives the distinct-food filter and the 3-thumbnail cap.
@Test func categoryKeyFollowsFirstLoggedDistinctFood() {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    let card = MealCardSummary.make(slot: .dinner, items: [
        MealItemInput(identity: a, name: "A", kcal: 10, loggedAt: base, categoryKey: "food-steak"),
        MealItemInput(identity: a, name: "A", kcal: 10, loggedAt: base.addingTimeInterval(60), categoryKey: "food-steak"),
        MealItemInput(identity: b, name: "B", kcal: 10, loggedAt: base.addingTimeInterval(120), categoryKey: "beer"),
        MealItemInput(identity: c, name: "C", kcal: 10, loggedAt: base.addingTimeInterval(180), categoryKey: "food-apple"),
        MealItemInput(identity: d, name: "D", kcal: 10, loggedAt: base.addingTimeInterval(240), categoryKey: "food-bread"),
    ])
    #expect(card.thumbnails.map(\.categoryKey) == ["food-steak", "beer", "food-apple"])
    #expect(card.overflowCount == 1)
}
