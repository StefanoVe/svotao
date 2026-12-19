import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

@Suite @MainActor
struct EstimateMarkTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var repository: DiaryRepository { DiaryRepository(context: context) }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeFood(source: FoodSource, kcal: Double = 200) -> Food {
        let food = Food(
            name: "Test food", nutrients: Nutrients(kcal: kcal, fat: 5, carbs: 20, protein: 10),
            source: source)
        context.insert(food)
        return food
    }

    private func makeDefaults() -> UserDefaults {
        let suite = "EstimateMarkTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func logFromAIEstimateFoodMarksEntry() throws {
        let entry = try repository.log(
            food: makeFood(source: .aiEstimate), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)

        #expect(entry.nutritionEstimated)
    }

    @Test func logFromOtherSourcesLeavesEntryUnmarked() throws {
        for source in [FoodSource.manual, .openFoodFacts, .labelScan, .yazio] {
            let entry = try repository.log(
                food: makeFood(source: source), quantity: 100, unit: .g, slot: .lunch, day: day,
                origin: .manual)

            #expect(entry.nutritionEstimated == false)
        }
    }

    @Test func logFromRecipeLeavesEntryUnmarked() throws {
        let recipe = Recipe(name: "Test recipe", servings: 2)
        context.insert(recipe)

        let entry = try repository.log(
            recipe: recipe, quantity: 1, unit: .serving, slot: .dinner, day: day, origin: .manual)

        #expect(entry.nutritionEstimated == false)
    }

    @Test func updateOfQuantityKeepsTheMark() throws {
        let entry = try repository.log(
            food: makeFood(source: .aiEstimate), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)

        try repository.update(entry, quantity: 150, unit: .g, servingLabel: nil, slot: .dinner, day: day)

        #expect(entry.nutritionEstimated)
    }

    @Test func updateOfEstimatedEntryRescalesItsOwnSnapshot() throws {
        let food = makeFood(source: .aiEstimate, kcal: 200)
        let entry = try repository.log(
            food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        #expect(entry.nutrientsSnapshot.kcal == 200)

        food.nutrients = Nutrients(kcal: 400, fat: 5, carbs: 20, protein: 10)
        try repository.update(entry, quantity: 200, unit: .g, servingLabel: nil, slot: .lunch, day: day)

        #expect(entry.nutrientsSnapshot.kcal == 400)
        #expect(entry.nutrientsSnapshot.kcal != food.nutrients.forAmount(200).kcal)
    }

    @Test func copyCarriesTheSourceEntryMarkNotTheFoodSource() throws {
        let estimated = try repository.log(
            food: makeFood(source: .aiEstimate), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        let manual = try repository.log(
            food: makeFood(source: .manual), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        manual.nutritionEstimated = true

        let nextDay = Date(timeIntervalSince1970: 1_800_086_400)
        try repository.copy([estimated], to: nextDay, slot: .breakfast)
        try repository.copy([manual], to: nextDay, slot: .breakfast)

        let copies = try repository.entries(on: nextDay)
        #expect(copies.count == 2)
        #expect(copies.allSatisfy { $0.origin == .copy })
        #expect(copies.allSatisfy { $0.nutritionEstimated })
    }

    @Test func copyOfUnmarkedEntryStaysUnmarked() throws {
        let entry = try repository.log(
            food: makeFood(source: .aiEstimate), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        entry.nutritionEstimated = false

        let nextDay = Date(timeIntervalSince1970: 1_800_086_400)
        try repository.copy([entry], to: nextDay)

        let copies = try repository.entries(on: nextDay)
        #expect(copies.count == 1)
        #expect(copies.first?.nutritionEstimated == false)
    }

    @Test func assistantOriginRoundTripsThroughStoredRaw() throws {
        let entry = try repository.log(
            food: makeFood(source: .manual), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .assistant)

        #expect(entry.originRaw == "assistant")
        #expect(entry.origin == .assistant)
        #expect(EntryOrigin(rawValue: "freeText") == .freeText)
    }

    @Test func migrationMarksEntriesOfAIEstimateFoodsAndIsIdempotent() throws {
        let estimateFood = makeFood(source: .aiEstimate)
        let manualFood = makeFood(source: .manual)
        let estimated = try repository.log(
            food: estimateFood, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        let manual = try repository.log(
            food: manualFood, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        estimated.nutritionEstimated = false
        let defaults = makeDefaults()

        EstimateMarkMigration.runOnce(context: context, defaults: defaults)
        #expect(estimated.nutritionEstimated)
        #expect(manual.nutritionEstimated == false)

        manual.nutritionEstimated = false
        EstimateMarkMigration.runOnce(context: context, defaults: defaults)
        #expect(manual.nutritionEstimated == false)
        #expect(estimated.nutritionEstimated)
    }

    @Test func replaceValuesClearsTheMarkAndWritesUserValues() throws {
        let entry = try repository.log(
            food: makeFood(source: .aiEstimate, kcal: 200), quantity: 150, unit: .g, slot: .lunch,
            day: day, origin: .manual)

        try repository.replaceValues(entry, per100: Nutrients(kcal: 300, fat: 10, carbs: 30, protein: 5))

        #expect(entry.nutritionEstimated == false)
        #expect(entry.nutrientsSnapshot.kcal == 450)
        #expect(entry.nutrientsSnapshot.fat == 15)
    }

    @Test func replaceValuesLeavesTheFoodUntouched() throws {
        let food = makeFood(source: .aiEstimate, kcal: 200)
        let entry = try repository.log(
            food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)

        try repository.replaceValues(entry, per100: Nutrients(kcal: 300, fat: 10, carbs: 30, protein: 5))

        #expect(food.nutrients.kcal == 200)
        #expect(entry.food === food)
    }

    @Test func replaceFoodToOtherSourcesClearsTheMark() throws {
        for source in [FoodSource.manual, .openFoodFacts, .labelScan, .yazio] {
            let entry = try repository.log(
                food: makeFood(source: .aiEstimate), quantity: 100, unit: .g, slot: .lunch, day: day,
                origin: .manual)

            try repository.replaceFood(entry, with: makeFood(source: source, kcal: 120))

            #expect(entry.nutritionEstimated == false)
        }
    }

    @Test func replaceFoodToAIEstimateSetsTheMark() throws {
        let entry = try repository.log(
            food: makeFood(source: .manual), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)

        try repository.replaceFood(entry, with: makeFood(source: .aiEstimate))

        #expect(entry.nutritionEstimated)
    }

    @Test func replaceFoodRecomputesTheSnapshotFromTheNewFood() throws {
        let entry = try repository.log(
            food: makeFood(source: .manual, kcal: 200), quantity: 200, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        let replacement = makeFood(source: .yazio, kcal: 50)

        try repository.replaceFood(entry, with: replacement)

        #expect(entry.food === replacement)
        #expect(entry.nutrientsSnapshot.kcal == 100)
    }
}
