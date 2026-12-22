import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct EstimateMarkLogCase: CustomTestStringConvertible, Sendable {
    let label: String
    let source: FoodSource?
    let expectedMark: Bool

    var testDescription: String { label }
}

enum EstimateMarkEdit: Sendable {
    case updateQuantity
    case replaceValues
}

struct EstimateMarkEditCase: CustomTestStringConvertible, Sendable {
    let label: String
    let edit: EstimateMarkEdit
    let expectedMark: Bool

    var testDescription: String { label }
}

struct EstimateMarkCopyCase: CustomTestStringConvertible, Sendable {
    let label: String
    let source: FoodSource
    let forcedMark: Bool?
    let expectedMark: Bool

    var testDescription: String { label }
}

struct EstimateMarkReplaceFoodCase: CustomTestStringConvertible, Sendable {
    let label: String
    let replacementSource: FoodSource
    let expectedMark: Bool

    var testDescription: String { label }
}

private let logCases: [EstimateMarkLogCase] = [
    EstimateMarkLogCase(label: "ai estimate food marks the entry", source: .aiEstimate, expectedMark: true),
    EstimateMarkLogCase(label: "manual food leaves it unmarked", source: .manual, expectedMark: false),
    EstimateMarkLogCase(label: "open food facts food leaves it unmarked", source: .openFoodFacts, expectedMark: false),
    EstimateMarkLogCase(label: "label scan food leaves it unmarked", source: .labelScan, expectedMark: false),
    EstimateMarkLogCase(label: "yazio food leaves it unmarked", source: .yazio, expectedMark: false),
    EstimateMarkLogCase(label: "recipe leaves it unmarked", source: nil, expectedMark: false),
]

private let editCases: [EstimateMarkEditCase] = [
    EstimateMarkEditCase(label: "a quantity update keeps the mark and rescales its own snapshot", edit: .updateQuantity, expectedMark: true),
    EstimateMarkEditCase(label: "replacing the values clears the mark and keeps the food", edit: .replaceValues, expectedMark: false),
]

private let copyCases: [EstimateMarkCopyCase] = [
    EstimateMarkCopyCase(label: "estimated entry copies its mark", source: .aiEstimate, forcedMark: nil, expectedMark: true),
    EstimateMarkCopyCase(label: "marked manual entry copies its mark", source: .manual, forcedMark: true, expectedMark: true),
    EstimateMarkCopyCase(label: "unmarked entry copies unmarked", source: .aiEstimate, forcedMark: false, expectedMark: false),
]

private let replaceFoodCases: [EstimateMarkReplaceFoodCase] = [
    EstimateMarkReplaceFoodCase(label: "manual food clears the mark", replacementSource: .manual, expectedMark: false),
    EstimateMarkReplaceFoodCase(label: "open food facts food clears the mark", replacementSource: .openFoodFacts, expectedMark: false),
    EstimateMarkReplaceFoodCase(label: "label scan food clears the mark", replacementSource: .labelScan, expectedMark: false),
    EstimateMarkReplaceFoodCase(label: "yazio food clears the mark", replacementSource: .yazio, expectedMark: false),
    EstimateMarkReplaceFoodCase(label: "ai estimate food sets the mark", replacementSource: .aiEstimate, expectedMark: true),
]

@Suite @MainActor
struct EstimateMarkTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var repository: DiaryRepository { DiaryRepository(context: context) }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    private let nextDay = Date(timeIntervalSince1970: 1_800_086_400)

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

    @Test(arguments: logCases)
    func logMarksTheEntryOnlyWhenItIsAnAIEstimate(_ scenario: EstimateMarkLogCase) throws {
        let entry: DiaryEntry
        if let source = scenario.source {
            entry = try repository.log(
                food: makeFood(source: source), quantity: 100, unit: .g, slot: .lunch, day: day,
                origin: .manual)
        } else {
            let recipe = Recipe(name: "Test recipe", servings: 2)
            context.insert(recipe)
            entry = try repository.log(
                recipe: recipe, quantity: 1, unit: .serving, slot: .dinner, day: day, origin: .manual)
        }

        #expect(entry.nutritionEstimated == scenario.expectedMark)
    }

    @Test(arguments: editCases)
    func editingAnEstimatedEntryKeepsOrClearsTheMark(_ scenario: EstimateMarkEditCase) throws {
        let food = makeFood(source: .aiEstimate, kcal: 200)
        let entry = try repository.log(
            food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        #expect(entry.nutrientsSnapshot.kcal == 200)

        switch scenario.edit {
        case .updateQuantity:
            food.nutrients = Nutrients(kcal: 400, fat: 5, carbs: 20, protein: 10)
            try repository.update(entry, quantity: 200, unit: .g, servingLabel: nil, slot: .dinner, day: day)

            #expect(entry.nutrientsSnapshot.kcal == 400)
            #expect(entry.nutrientsSnapshot.kcal != food.nutrients.forAmount(200).kcal)
        case .replaceValues:
            try repository.replaceValues(entry, per100: Nutrients(kcal: 300, fat: 10, carbs: 30, protein: 5))

            #expect(entry.nutrientsSnapshot.kcal == 300)
            #expect(entry.nutrientsSnapshot.fat == 10)
            #expect(food.nutrients.kcal == 200)
            #expect(entry.food === food)
        }

        #expect(entry.nutritionEstimated == scenario.expectedMark)
    }

    @Test(arguments: copyCases)
    func copyCarriesTheSourceEntryMark(_ scenario: EstimateMarkCopyCase) throws {
        let entry = try repository.log(
            food: makeFood(source: scenario.source), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        if let forcedMark = scenario.forcedMark {
            entry.nutritionEstimated = forcedMark
        }

        try repository.copy([entry], to: nextDay, slot: .breakfast)

        let copies = try repository.entries(on: nextDay)
        #expect(copies.count == 1)
        #expect(copies.allSatisfy { $0.origin == .copy })
        #expect(copies.allSatisfy { $0.nutritionEstimated == scenario.expectedMark })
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

    @Test(arguments: replaceFoodCases)
    func replaceFoodSetsTheMarkFromTheNewFoodAndRecomputesTheSnapshot(_ scenario: EstimateMarkReplaceFoodCase) throws {
        let initialSource: FoodSource = scenario.replacementSource == .aiEstimate ? .manual : .aiEstimate
        let entry = try repository.log(
            food: makeFood(source: initialSource), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)
        let replacement = makeFood(source: scenario.replacementSource, kcal: 120)

        try repository.replaceFood(entry, with: replacement)

        #expect(entry.food === replacement)
        #expect(entry.nutritionEstimated == scenario.expectedMark)
        #expect(entry.nutrientsSnapshot.kcal == 120)
    }

    @Test func updatingACustomisedEntryRescalesItsOwnValuesNotTheFoods() throws {
        let food = makeFood(source: .manual, kcal: 200)
        let entry = try repository.log(
            food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        try repository.replaceValues(entry, per100: Nutrients(kcal: 300, fat: 10, carbs: 30, protein: 5))

        try repository.update(entry, quantity: 200, unit: .g, servingLabel: nil, slot: .lunch, day: day)

        #expect(entry.nutrientsSnapshot.kcal == 600)
        #expect(entry.nutrientsSnapshot.kcal != food.nutrients.forAmount(200).kcal)
    }

    @Test func duplicateUsesThePassedQuantitySlotAndDayAndLeavesTheOriginal() throws {
        let entry = try repository.log(
            food: makeFood(source: .manual, kcal: 200), quantity: 100, unit: .g, slot: .lunch, day: day,
            origin: .manual)

        try repository.duplicate(
            entry, quantity: 50, unit: .g, servingLabel: nil, slot: .snack, day: nextDay)

        let copies = try repository.entries(on: nextDay)
        #expect(copies.count == 1)
        #expect(copies.first?.origin == .copy)
        #expect(copies.first?.quantity == 50)
        #expect(copies.first?.mealSlot == .snack)
        #expect(copies.first?.nutrientsSnapshot.kcal == 100)
        #expect(entry.quantity == 100)
        #expect(entry.nutrientsSnapshot.kcal == 200)
        let originals = try repository.entries(on: day)
        #expect(originals.count == 1)
    }
}
