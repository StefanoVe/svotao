import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct EstimateInvalidCase: CustomTestStringConvertible, Sendable {
    let label: String
    let name: String
    let per100: Nutrients
    let portionGrams: Double

    var testDescription: String { label }
}

struct EstimateForeignSourceCase: CustomTestStringConvertible, Sendable {
    let label: String
    let source: FoodSource

    var testDescription: String { label }
}

enum EstimateUndoScenario: Sendable {
    case restoreUpdate
    case deleteUnusedCreation
    case keepUsedCreation
}

struct EstimateUndoCase: CustomTestStringConvertible, Sendable {
    let label: String
    let scenario: EstimateUndoScenario
    let expectedFoodCount: Int

    var testDescription: String { label }
}

private let estimateChicken = Nutrients(kcal: 180, fat: 8, carbs: 4, protein: 24)
private let estimatePasta = Nutrients(kcal: 350, fat: 12, carbs: 50, protein: 12)

private let invalidEstimateCases: [EstimateInvalidCase] = [
    EstimateInvalidCase(label: "kcal above 900", name: "Pollo", per100: Nutrients(kcal: 1000, fat: 1, carbs: 1, protein: 1), portionGrams: 100),
    EstimateInvalidCase(label: "macros above 100 g", name: "Pollo", per100: Nutrients(kcal: 100, fat: 60, carbs: 50, protein: 10), portionGrams: 100),
    EstimateInvalidCase(label: "negative fat", name: "Pollo", per100: Nutrients(kcal: 100, fat: -1, carbs: 1, protein: 1), portionGrams: 100),
    EstimateInvalidCase(label: "salt above 100 g", name: "Pollo", per100: Nutrients(kcal: 100, fat: 1, carbs: 1, protein: 1, salt: 120), portionGrams: 100),
    EstimateInvalidCase(label: "zero portion", name: "Pollo", per100: estimateChicken, portionGrams: 0),
    EstimateInvalidCase(label: "portion above 2000 g", name: "Pollo", per100: estimateChicken, portionGrams: 2001),
    EstimateInvalidCase(label: "blank name", name: "   ", per100: estimateChicken, portionGrams: 100),
    EstimateInvalidCase(label: "name above 80 characters", name: String(repeating: "a", count: 81), per100: estimateChicken, portionGrams: 100),
]

private let foreignSourceCases: [EstimateForeignSourceCase] = [
    EstimateForeignSourceCase(label: "manual food is never updated", source: .manual),
    EstimateForeignSourceCase(label: "open food facts food is never updated", source: .openFoodFacts),
    EstimateForeignSourceCase(label: "label scan food is never updated", source: .labelScan),
    EstimateForeignSourceCase(label: "yazio food is never updated", source: .yazio),
]

private let undoCases: [EstimateUndoCase] = [
    EstimateUndoCase(label: "undo of an update restores the previous values", scenario: .restoreUpdate, expectedFoodCount: 1),
    EstimateUndoCase(label: "undo of a creation deletes an unused food", scenario: .deleteUnusedCreation, expectedFoodCount: 0),
    EstimateUndoCase(label: "undo of a creation keeps a food an entry uses", scenario: .keepUsedCreation, expectedFoodCount: 1),
]

@Suite @MainActor
struct EstimateFoodSaverTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var saver: EstimateFoodSaver { EstimateFoodSaver(context: context) }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    private func allFoods() throws -> [Food] {
        try context.fetch(FetchDescriptor<Food>())
    }

    private func createEstimate(name: String = "Pollo al curry") throws -> EstimateUpsertResult {
        try saver.upsert(name: name, basis: .per100g, per100: estimateChicken, portionGrams: 250)
    }

    @Test func estimateIsCreatedThenUpdatedInPlaceAndPastEntriesKeepTheirSnapshot() throws {
        let first = try createEstimate().food
        let firstUpdatedAt = first.updatedAt

        #expect(first.sourceRaw == "aiEstimate")
        #expect(first.source == .aiEstimate)
        #expect(first.barcode == nil)
        #expect(first.sourceProductId == nil)
        #expect(first.name == "Pollo al curry")
        #expect(first.basis == .per100g)
        #expect(first.nutrients == estimateChicken)
        #expect(first.servings == [Serving(label: "porzione stimata", grams: 250)])
        #expect(try allFoods().count == 1)

        let entry = try DiaryRepository(context: context).log(
            food: first, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .assistant)

        let second = try saver.upsert(
            name: "  pollo   AL curry ", basis: .per100ml, per100: estimatePasta, portionGrams: 300
        ).food

        #expect(second.id == first.id)
        #expect(second.name == "Pollo al curry")
        #expect(second.nutrients == estimatePasta)
        #expect(second.basis == .per100ml)
        #expect(second.servings == [Serving(label: "porzione stimata", grams: 300)])
        #expect(second.updatedAt >= firstUpdatedAt)
        #expect(try allFoods().count == 1)
        #expect(entry.nutrientsSnapshot.kcal == 180)
        #expect(first.nutrients.kcal == 350)
    }

    @Test(arguments: foreignSourceCases)
    func foodsOfOtherSourcesAreNeverUpdatedOrMerged(_ scenario: EstimateForeignSourceCase) throws {
        let other = Food(name: "Pollo al curry", nutrients: estimatePasta, source: scenario.source)
        context.insert(other)

        let result = try saver.upsert(
            name: "pollo al curry", basis: .per100g, per100: estimateChicken, portionGrams: 250)

        #expect(other.nutrients == estimatePasta)
        #expect(other.source == scenario.source)
        #expect(result.food.id != other.id)
        #expect(result.food.source == .aiEstimate)
    }

    @Test(arguments: invalidEstimateCases)
    func invalidEstimatesAreRejectedBeforeSaving(_ scenario: EstimateInvalidCase) throws {
        #expect(throws: EstimateFoodSaverError.invalidEstimate) {
            try saver.upsert(
                name: scenario.name, basis: .per100g, per100: scenario.per100,
                portionGrams: scenario.portionGrams)
        }
        #expect(try allFoods().isEmpty)
    }

    @Test(arguments: undoCases)
    func undoRestoresOrRemovesTheEstimateFood(_ scenario: EstimateUndoCase) throws {
        switch scenario.scenario {
        case .restoreUpdate:
            let created = try createEstimate()
            let updated = try saver.upsert(
                name: "Pollo al curry", basis: .per100ml, per100: estimatePasta, portionGrams: 300)

            try saver.undo(updated.undo)

            #expect(created.food.nutrients == estimateChicken)
            #expect(created.food.basis == .per100g)
            #expect(created.food.servings == [Serving(label: "porzione stimata", grams: 250)])
        case .deleteUnusedCreation:
            let created = try createEstimate()

            try saver.undo(created.undo)
        case .keepUsedCreation:
            let created = try createEstimate()
            try DiaryRepository(context: context).log(
                food: created.food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .assistant)

            try saver.undo(created.undo)
        }

        #expect(try allFoods().count == scenario.expectedFoodCount)
    }
}
