import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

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

    @Test func nothingIsSavedBeforeLogging() throws {
        _ = row(candidate(provider: .yazio))

        #expect(try entries().isEmpty)
        #expect(try foodCount() == 0)
    }

    @Test func yazioCandidateBecomesFoodAndEntryWithScaledValues() throws {
        let result = try AssistantLogger(context: context).log([
            row(candidate(provider: .yazio, productId: "yazio-7", kcal: 120), grams: 150),
        ])

        let entry = try #require(try entries().first)
        #expect(result.entryIds == [entry.id])
        #expect(entry.food?.sourceRaw == "yazio")
        #expect(entry.food?.sourceProductId == "yazio-7")
        #expect(entry.quantity == 150)
        #expect(entry.unit == .g)
        #expect(entry.nutrientsSnapshot.kcal == 180)
        #expect(entry.nutrientsSnapshot.carbs == 60)
    }

    @Test func openFoodFactsCandidateBecomesFoodAndEntry() throws {
        let result = try AssistantLogger(context: context).log([
            row(candidate(provider: .openFoodFacts, productId: "4001234567890", kcal: 200,
                          barcode: "4001234567890"), grams: 50),
        ])

        let entry = try #require(try entries().first)
        #expect(result.entryIds == [entry.id])
        #expect(entry.food?.sourceRaw == "openFoodFacts")
        #expect(entry.food?.barcode == "4001234567890")
        #expect(entry.nutrientsSnapshot.kcal == 100)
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

    @Test func everyLoggedEntryHasAssistantOriginAndIsNotEstimated() throws {
        _ = try AssistantLogger(context: context).log([
            row(candidate(provider: .yazio, productId: "a")),
            row(candidate(provider: .openFoodFacts, productId: "b")),
        ])

        let logged = try entries()
        #expect(logged.count == 2)
        #expect(logged.allSatisfy { $0.originRaw == "assistant" })
        #expect(logged.allSatisfy { !$0.nutritionEstimated })
    }

    @Test func severalFoodsKeepTheirOwnDayAndMeal() throws {
        let result = try AssistantLogger(context: context).log([
            row(candidate(provider: .yazio, productId: "a"), meal: .breakfast, day: today),
            row(candidate(provider: .yazio, productId: "b"), meal: .dinner, day: day(offset: 1)),
        ])

        let logged = try entries().sorted { $0.mealSlot < $1.mealSlot }
        #expect(result.entryIds.count == 2)
        #expect(logged.map(\.mealSlot) == [.breakfast, .dinner])
        #expect(logged.map(\.day) == [today, day(offset: 1)])
    }

    @Test func rowWithoutChosenCandidateStopsBeforeAnySave() throws {
        #expect(throws: AssistantLoggerError.noChosenCandidate) {
            try AssistantLogger(context: context).log([
                row(candidate(provider: .yazio, productId: "a")),
                row(nil),
            ])
        }

        #expect(try entries().isEmpty)
        #expect(try foodCount() == 0)
    }

    @Test func undoRemovesExactlyTheEntriesJustLogged() throws {
        let earlier = Food(
            name: "Mela", nutrients: Nutrients(kcal: 52, fat: 0, carbs: 14, protein: 0), source: .manual)
        context.insert(earlier)
        let existing = try DiaryRepository(context: context).log(
            food: earlier, quantity: 100, unit: .g, slot: .snack, day: today, origin: .manual)

        let logger = AssistantLogger(context: context)
        let result = try logger.log([
            row(candidate(provider: .yazio, productId: "a")),
            row(candidate(provider: .openFoodFacts, productId: "b")),
        ])
        try logger.undo(result)

        let remaining = try entries()
        #expect(remaining.map(\.id) == [existing.id])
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

    @Test func estimateRowSavesAnAIEstimateFoodAndMarksTheEntryEstimated() throws {
        let result = try AssistantLogger(context: context).log([estimateRow()])

        let entry = try #require(try entries().first)
        #expect(result.entryIds == [entry.id])
        #expect(entry.food?.source == .aiEstimate)
        #expect(entry.nutritionEstimated)
        #expect(entry.originRaw == "assistant")
        #expect(entry.nutrientsSnapshot.kcal == 450)
        #expect(try aiEstimateFoods().map(\.name) == ["Pollo al curry"])
        #expect(result.estimateUndo.count == 1)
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

    @Test func undoOfAnEstimateRemovesTheEntryAndTheCreatedFood() throws {
        let logger = AssistantLogger(context: context)
        let result = try logger.log([estimateRow()])

        try logger.undo(result)

        #expect(try entries().isEmpty)
        #expect(try foodCount() == 0)
    }

    @Test func mixedRowsLogCandidatesAndEstimatesTogether() throws {
        let result = try AssistantLogger(context: context).log([
            row(candidate(provider: .yazio, productId: "a")),
            estimateRow(meal: .breakfast),
        ])

        let logged = try entries()
        #expect(result.entryIds.count == 2)
        #expect(logged.filter(\.nutritionEstimated).count == 1)
        #expect(result.estimateUndo.count == 1)
    }

    @Test func estimateRowWithoutValuesStopsBeforeAnySave() throws {
        var broken = estimateRow()
        broken.estimate = nil

        #expect(throws: AssistantLoggerError.noChosenCandidate) {
            try AssistantLogger(context: context).log([broken])
        }

        #expect(try entries().isEmpty)
        #expect(try aiEstimateFoods().isEmpty)
    }
}
