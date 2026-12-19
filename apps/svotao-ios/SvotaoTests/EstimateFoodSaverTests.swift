import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

@Suite @MainActor
struct EstimateFoodSaverTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var saver: EstimateFoodSaver { EstimateFoodSaver(context: context) }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    private let chicken = Nutrients(kcal: 180, fat: 8, carbs: 4, protein: 24)
    private let pasta = Nutrients(kcal: 350, fat: 12, carbs: 50, protein: 12)

    private func allFoods() throws -> [Food] {
        try context.fetch(FetchDescriptor<Food>())
    }

    private func createEstimate(name: String = "Pollo al curry") throws -> EstimateUpsertResult {
        try saver.upsert(name: name, basis: .per100g, per100: chicken, portionGrams: 250)
    }

    @Test func firstEstimateCreatesAnAIEstimateFood() throws {
        let food = try createEstimate().food

        #expect(food.sourceRaw == "aiEstimate")
        #expect(food.source == .aiEstimate)
        #expect(food.barcode == nil)
        #expect(food.sourceProductId == nil)
        #expect(food.name == "Pollo al curry")
        #expect(food.basis == .per100g)
        #expect(food.nutrients == chicken)
        #expect(food.servings == [Serving(label: "porzione stimata", grams: 250)])
        #expect(try allFoods().count == 1)
    }

    @Test func sameNameUpdatesValuesKeepingIdAndName() throws {
        let first = try createEstimate().food
        let firstUpdatedAt = first.updatedAt

        let second = try saver.upsert(
            name: "  pollo   AL curry ", basis: .per100ml, per100: pasta, portionGrams: 300
        ).food

        #expect(second.id == first.id)
        #expect(second.name == "Pollo al curry")
        #expect(second.nutrients == pasta)
        #expect(second.basis == .per100ml)
        #expect(second.servings == [Serving(label: "porzione stimata", grams: 300)])
        #expect(second.updatedAt >= firstUpdatedAt)
        #expect(try allFoods().count == 1)
    }

    @Test func pastEntriesKeepTheirSnapshotAfterAnUpdate() throws {
        let food = try createEstimate().food
        let entry = try DiaryRepository(context: context).log(
            food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .assistant)

        _ = try saver.upsert(name: "Pollo al curry", basis: .per100g, per100: pasta, portionGrams: 250)

        #expect(entry.nutrientsSnapshot.kcal == 180)
        #expect(food.nutrients.kcal == 350)
    }

    @Test func foodsOfOtherSourcesAreNeverUpdatedOrMerged() throws {
        for source in [FoodSource.manual, .openFoodFacts, .labelScan, .yazio] {
            let other = Food(name: "Pollo al curry", nutrients: pasta, source: source)
            context.insert(other)

            let result = try saver.upsert(
                name: "pollo al curry", basis: .per100g, per100: chicken, portionGrams: 250)

            #expect(other.nutrients == pasta)
            #expect(other.source == source)
            #expect(result.food.id != other.id)
            #expect(result.food.source == .aiEstimate)
        }
    }

    @Test func invalidEstimatesAreRejectedBeforeSaving() throws {
        let invalid: [(name: String, per100: Nutrients, portionGrams: Double)] = [
            ("Pollo", Nutrients(kcal: 1000, fat: 1, carbs: 1, protein: 1), 100),
            ("Pollo", Nutrients(kcal: 100, fat: 60, carbs: 50, protein: 10), 100),
            ("Pollo", Nutrients(kcal: 100, fat: -1, carbs: 1, protein: 1), 100),
            ("Pollo", Nutrients(kcal: 100, fat: 1, carbs: 1, protein: 1, salt: 120), 100),
            ("Pollo", chicken, 0),
            ("Pollo", chicken, 2001),
            ("   ", chicken, 100),
            (String(repeating: "a", count: 81), chicken, 100),
        ]

        for estimate in invalid {
            #expect(throws: EstimateFoodSaverError.invalidEstimate) {
                try saver.upsert(
                    name: estimate.name, basis: .per100g, per100: estimate.per100,
                    portionGrams: estimate.portionGrams)
            }
        }
        #expect(try allFoods().isEmpty)
    }

    @Test func undoOfAnUpdateRestoresThePreviousValues() throws {
        let created = try createEstimate()
        let updated = try saver.upsert(
            name: "Pollo al curry", basis: .per100ml, per100: pasta, portionGrams: 300)

        try saver.undo(updated.undo)

        #expect(created.food.nutrients == chicken)
        #expect(created.food.basis == .per100g)
        #expect(created.food.servings == [Serving(label: "porzione stimata", grams: 250)])
        #expect(try allFoods().count == 1)
    }

    @Test func undoOfACreationDeletesTheFoodWhenNothingUsesIt() throws {
        let created = try createEstimate()

        try saver.undo(created.undo)

        #expect(try allFoods().isEmpty)
    }

    @Test func undoOfACreationKeepsTheFoodWhenAnEntryUsesIt() throws {
        let created = try createEstimate()
        try DiaryRepository(context: context).log(
            food: created.food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .assistant)

        try saver.undo(created.undo)

        #expect(try allFoods().count == 1)
    }
}
