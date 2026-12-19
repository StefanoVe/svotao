import Foundation
import Testing
@testable import NutritionCore

private let base = Date(timeIntervalSince1970: 1_800_000_000)
private let early = UUID(), middle = UUID(), late = UUID()
private let sameFood = UUID()
private let foodA = UUID(), foodB = UUID(), foodC = UUID(), foodD = UUID()

private func item(_ id: UUID = UUID(), name: String = "Food", kcal: Double = 100, minute: Int = 0) -> MealItemInput {
    MealItemInput(identity: id, name: name, kcal: kcal, loggedAt: base.addingTimeInterval(Double(minute) * 60))
}

private func items(count: Int, kcal: Double = 100) -> [MealItemInput] {
    (0..<count).map { item(name: "Food \($0)", kcal: kcal, minute: $0) }
}

private let repeatedFoodItems = [
    item(foodA, minute: 8), item(foodB, minute: 8), item(foodA, minute: 9), item(foodC, minute: 10), item(foodD, minute: 11),
]

private typealias CountRow = Row<(items: [MealItemInput], kcal: Int, entries: Int, distinct: Int, thumbnails: Int, overflow: Int)>

private let countRows: [CountRow] = [
    .init("empty slot", ([], 0, 0, 0, 0, 0)),
    .init("two entries show both without overflow", (items(count: 2, kcal: 150), 300, 2, 2, 2, 0)),
    .init("three entries fill the stack without overflow", (items(count: 3), 300, 3, 3, 3, 0)),
    .init("one entry has no overflow", (items(count: 1), 100, 1, 1, 1, 0)),
    .init("five distinct foods overflow by two", (items(count: 5), 500, 5, 5, 3, 2)),
    .init("thirty entries cap thumbnails and count all", (items(count: 30, kcal: 10.2), 306, 30, 30, 3, 27)),
    .init("kcal is rounded once after summing", ([item(kcal: 0.6), item(kcal: 0.6)], 1, 2, 2, 2, 0)),
    .init("duplicates of one food count once", ([item(sameFood, minute: 0), item(sameFood, minute: 5), item(sameFood, minute: 9)], 300, 3, 1, 1, 0)),
    .init("repeated foods do not add thumbnails", (repeatedFoodItems, 500, 5, 4, 3, 1)),
]

@Test(arguments: countRows)
private func cardCountsKcalAndOverflow(_ row: CountRow) {
    let value = row.value
    let card = MealCardSummary.make(slot: .lunch, items: value.items)
    let actual: [Int] = [card.kcal, card.entryCount, card.distinctFoodCount, card.thumbnails.count, card.overflowCount]
    let expected: [Int] = [value.kcal, value.entries, value.distinct, value.thumbnails, value.overflow]
    #expect(actual == expected)
}

private typealias ThumbnailOrderRow = Row<(items: [MealItemInput], identities: [UUID])>

private let thumbnailOrderRows: [ThumbnailOrderRow] = [
    .init("thumbnails follow logged order", ([item(late, name: "Late", minute: 12), item(early, name: "Early", minute: 8),
                                              item(middle, name: "Middle", minute: 10)], [early, middle, late])),
    .init("repeated foods are skipped", (repeatedFoodItems, [foodA, foodB, foodC])),
]

@Test(arguments: thumbnailOrderRows)
private func thumbnailsFollowLoggedOrderWithoutRepeats(_ row: ThumbnailOrderRow) {
    let card = MealCardSummary.make(slot: .dinner, items: row.value.items)
    #expect(card.thumbnails.map(\.identity) == row.value.identities)
}

private typealias CategoryKeyRow = Row<(items: [MealItemInput], keys: [String?])>

private let categoryKeyRows: [CategoryKeyRow] = {
    let apple = UUID(), unknown = UUID()
    return [
        .init("known and unknown category keys", ([
            MealItemInput(identity: apple, name: "Mela", kcal: 50, loggedAt: base, categoryKey: "food-apple"),
            MealItemInput(identity: unknown, name: "Boh", kcal: 50, loggedAt: base.addingTimeInterval(60)),
        ], ["food-apple", nil])),
        .init("key follows first logged distinct food", ([
            MealItemInput(identity: foodA, name: "A", kcal: 10, loggedAt: base, categoryKey: "food-steak"),
            MealItemInput(identity: foodA, name: "A", kcal: 10, loggedAt: base.addingTimeInterval(60), categoryKey: "food-steak"),
            MealItemInput(identity: foodB, name: "B", kcal: 10, loggedAt: base.addingTimeInterval(120), categoryKey: "beer"),
            MealItemInput(identity: foodC, name: "C", kcal: 10, loggedAt: base.addingTimeInterval(180), categoryKey: "food-apple"),
            MealItemInput(identity: foodD, name: "D", kcal: 10, loggedAt: base.addingTimeInterval(240), categoryKey: "food-bread"),
        ], ["food-steak", "beer", "food-apple"])),
    ]
}()

@Test(arguments: categoryKeyRows)
private func thumbnailsCarryCategoryKeys(_ row: CategoryKeyRow) {
    let card = MealCardSummary.make(slot: .dinner, items: row.value.items)
    #expect(card.thumbnails.map(\.categoryKey) == row.value.keys)
}

@Test func thumbnailCarriesIdentityAndMonogram() {
    let id = UUID()
    let card = MealCardSummary.make(slot: .lunch, items: [item(id, name: "Yogurt", minute: 1)])
    #expect(card.thumbnails.first?.identity == id)
    #expect(card.thumbnails.first?.monogram.initial == "Y")
}
