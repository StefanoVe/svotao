import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct AssistantLoggerCandidateCase: CustomTestStringConvertible, Sendable {
    let label: String
    let provider: ProviderID
    let productId: String
    let kcal: Double
    let grams: Double
    let barcode: String?
    let expectedSource: String
    let expectedKcal: Double
    let expectedCarbs: Double

    var testDescription: String { label }
}

enum AssistantLoggerFailingRow: Sendable {
    case missingCandidate
    case estimateWithoutValues
}

struct AssistantLoggerFailureCase: CustomTestStringConvertible, Sendable {
    let label: String
    let failingRow: AssistantLoggerFailingRow

    var testDescription: String { label }
}

enum AssistantLoggerUndoScenario: Sendable {
    case candidates
    case estimate
}

struct AssistantLoggerUndoCase: CustomTestStringConvertible, Sendable {
    let label: String
    let scenario: AssistantLoggerUndoScenario

    var testDescription: String { label }
}

private let candidateCases: [AssistantLoggerCandidateCase] = [
    AssistantLoggerCandidateCase(
        label: "yazio candidate scales to 150 g", provider: .yazio, productId: "yazio-7", kcal: 120,
        grams: 150, barcode: nil, expectedSource: "yazio", expectedKcal: 180, expectedCarbs: 60),
    AssistantLoggerCandidateCase(
        label: "open food facts candidate keeps its barcode", provider: .openFoodFacts,
        productId: "4001234567890", kcal: 200, grams: 50, barcode: "4001234567890",
        expectedSource: "openFoodFacts", expectedKcal: 100, expectedCarbs: 20),
]

private let failureCases: [AssistantLoggerFailureCase] = [
    AssistantLoggerFailureCase(label: "row without chosen candidate", failingRow: .missingCandidate),
    AssistantLoggerFailureCase(label: "estimate row without values", failingRow: .estimateWithoutValues),
]

private let undoCases: [AssistantLoggerUndoCase] = [
    AssistantLoggerUndoCase(label: "undo of candidates removes only them", scenario: .candidates),
    AssistantLoggerUndoCase(label: "undo of an estimate removes its entry and created food", scenario: .estimate),
]

@Suite @MainActor
struct AssistantLoggerTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var calendar: Calendar { .current }

    private var today: Date { calendar.startOfDay(for: .now) }

    private func day(offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: today) ?? today
    }

    private func candidate(
        provider: ProviderID, productId: String = "p-1", name: String = "Pane integrale",
        kcal: Double = 120, barcode: String? = nil, missing: Set<NutrientKey> = []
    ) -> Candidate {
        Candidate(
            provider: provider, name: name, brand: "Forno", barcode: barcode, productId: productId,
            basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 2, carbs: 40, protein: 8),
            missingFields: missing)
    }

    private func row(
        _ candidate: Candidate?, grams: Double = 100, meal: MealSlot = .lunch, day: Date? = nil
    ) -> RequestedFood {
        RequestedFood(
            index: 0, query: candidate?.name ?? "", displayName: candidate?.name ?? "",
            portion: RequestedPortion(quantity: grams, unit: .g, grams: grams, portionAssumed: false),
            meal: meal, day: day ?? today, origin: .text, chosen: candidate)
    }

    private func entries() throws -> [DiaryEntry] {
        try context.fetch(FetchDescriptor<DiaryEntry>())
    }

    private func foodCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<Food>())
    }

    private func estimateRow(
        name: String = "Pollo al curry", per100: Nutrients = Nutrients(kcal: 180, fat: 8, carbs: 4, protein: 24),
        grams: Double = 250, meal: MealSlot = .dinner, day: Date? = nil
    ) -> RequestedFood {
        RequestedFood(
            index: 0, query: name, displayName: name,
            portion: RequestedPortion(quantity: grams, unit: .g, grams: grams, portionAssumed: false),
            meal: meal, day: day ?? today, origin: .text,
            estimate: Estimate(
                name: name, basis: .per100g, per100: per100, portionGrams: grams,
                automatic: true, sourcesAsked: [.yazio, .openFoodFacts]),
            state: .estimate)
    }

    private func aiEstimateFoods() throws -> [Food] {
        try context.fetch(FetchDescriptor<Food>()).filter { $0.sourceRaw == "aiEstimate" }
    }

    @Test(arguments: candidateCases)
    func candidateSourcesLogScaledAssistantEntries(_ scenario: AssistantLoggerCandidateCase) throws {
        let result = try AssistantLogger(context: context).log([
            row(
                candidate(
                    provider: scenario.provider, productId: scenario.productId, kcal: scenario.kcal,
                    barcode: scenario.barcode),
                grams: scenario.grams),
        ])

        let entry = try #require(try entries().first)
        #expect(result.entryIds == [entry.id])
        #expect(entry.food?.sourceRaw == scenario.expectedSource)
        #expect(entry.food?.barcode == scenario.barcode)
        #expect(entry.quantity == scenario.grams)
        #expect(entry.unit == .g)
        #expect(entry.nutrientsSnapshot.kcal == scenario.expectedKcal)
        #expect(entry.nutrientsSnapshot.carbs == scenario.expectedCarbs)
        #expect(entry.originRaw == "assistant")
        #expect(!entry.nutritionEstimated)
    }

    @Test func libraryCandidateReusesItsFood() throws {
        let food = Food(
            name: "Riso", nutrients: Nutrients(kcal: 350, fat: 1, carbs: 78, protein: 7), source: .manual)
        context.insert(food)
        try context.save()
        let libraryCandidate = Candidate(
            provider: .library, name: "Riso", productId: food.id.uuidString, basis: .per100g,
            nutrients: food.nutrients)

        _ = try AssistantLogger(context: context).log([row(libraryCandidate, grams: 200)])

        #expect(try foodCount() == 1)
        let entry = try #require(try entries().first)
        #expect(entry.food?.id == food.id)
        #expect(entry.nutrientsSnapshot.kcal == 700)
    }

    @Test func mixedRowsKeepTheirOwnDayMealAndEstimateFlag() throws {
        let result = try AssistantLogger(context: context).log([
            row(candidate(provider: .yazio, productId: "a"), meal: .breakfast, day: today),
            row(candidate(provider: .openFoodFacts, productId: "b"), meal: .dinner, day: day(offset: 1)),
            estimateRow(meal: .lunch),
        ])

        let logged = try entries()
        #expect(result.entryIds.count == 3)
        #expect(Set(logged.map(\.mealSlot)) == [.breakfast, .lunch, .dinner])
        #expect(logged.first { $0.mealSlot == .dinner }?.day == day(offset: 1))
        #expect(logged.filter(\.nutritionEstimated).map(\.mealSlot) == [.lunch])
        #expect(logged.allSatisfy { $0.originRaw == "assistant" })

        let estimated = try #require(logged.first { $0.nutritionEstimated })
        #expect(estimated.food?.source == .aiEstimate)
        #expect(estimated.nutrientsSnapshot.kcal == 450)
        #expect(try aiEstimateFoods().map(\.name) == ["Pollo al curry"])
        #expect(result.estimateUndo.count == 1)
    }

    @Test(arguments: failureCases)
    func rowFailuresStopBeforeAnySave(_ scenario: AssistantLoggerFailureCase) throws {
        let failing: RequestedFood
        switch scenario.failingRow {
        case .missingCandidate:
            failing = row(nil)
        case .estimateWithoutValues:
            var broken = estimateRow()
            broken.estimate = nil
            failing = broken
        }

        #expect(throws: AssistantLoggerError.noChosenCandidate) {
            try AssistantLogger(context: context).log([
                row(candidate(provider: .yazio, productId: "a")),
                failing,
            ])
        }

        #expect(try entries().isEmpty)
        #expect(try foodCount() == 0)
        #expect(try aiEstimateFoods().isEmpty)
    }

    @Test(arguments: undoCases)
    func undoRemovesExactlyTheEntriesJustLogged(_ scenario: AssistantLoggerUndoCase) throws {
        let earlier = Food(
            name: "Mela", nutrients: Nutrients(kcal: 52, fat: 0, carbs: 14, protein: 0), source: .manual)
        context.insert(earlier)
        let existing = try DiaryRepository(context: context).log(
            food: earlier, quantity: 100, unit: .g, slot: .snack, day: today, origin: .manual)

        let logger = AssistantLogger(context: context)
        let result: AssistantLogResult
        switch scenario.scenario {
        case .candidates:
            result = try logger.log([
                row(candidate(provider: .yazio, productId: "a")),
                row(candidate(provider: .openFoodFacts, productId: "b")),
            ])
        case .estimate:
            result = try logger.log([estimateRow()])
        }
        try logger.undo(result)

        #expect(try entries().map(\.id) == [existing.id])
        #expect(try aiEstimateFoods().isEmpty)
    }

    @Test func sameNameEstimateUpdatesTheFoodAndUndoRestoresItsValues() throws {
        let logger = AssistantLogger(context: context)
        let first = try logger.log([estimateRow()])
        let second = try logger.log([
            estimateRow(per100: Nutrients(kcal: 350, fat: 12, carbs: 50, protein: 12), grams: 300),
        ])

        #expect(try aiEstimateFoods().count == 1)
        #expect(try aiEstimateFoods().first?.nutrients.kcal == 350)

        try logger.undo(second)

        let restored = try #require(try aiEstimateFoods().first)
        #expect(restored.nutrients.kcal == 180)
        #expect(restored.servings.first?.grams == 250)
        #expect(try entries().map(\.id) == first.entryIds)

        try logger.undo(first)
        #expect(try aiEstimateFoods().isEmpty)
    }
}
