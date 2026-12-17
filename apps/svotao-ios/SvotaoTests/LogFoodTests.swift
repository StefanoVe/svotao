import FoodLookup
import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

/// Spec 002 T035: saving online products, the EAN rule and FR-009a (updates never change past entries).
@Suite @MainActor
struct LogFoodTests {
    /// The container is kept as a property: a context alone does not keep its container alive.
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private func yazioProduct(
        id: String = "yazio-1", kcal: Double = 120, eans: [String] = []
    ) -> RemoteProduct {
        RemoteProduct(
            barcode: "", name: "Pane integrale", brand: "Forno", quantity: nil, servingSize: nil,
            servingGrams: nil, basis: .per100g,
            nutrients: Nutrients(kcal: kcal, fat: 2, carbs: 40, protein: 8),
            missingFields: [], source: .yazio, sourceProductId: id)
    }

    @Test func savingYazioProductStoresSourceAndFetchTime() throws {
        let food = try OnlineFoodSaver(context: context).saveOnline(yazioProduct())

        #expect(food.sourceRaw == "yazio")
        #expect(food.sourceProductId == "yazio-1")
        #expect(food.sourceFetchedAt != nil)
    }

    @Test func savingSameProductTwiceReturnsSameFood() throws {
        let saver = OnlineFoodSaver(context: context)
        let first = try saver.saveOnline(yazioProduct())
        let second = try saver.saveOnline(yazioProduct())

        #expect(first.id == second.id)
        let count = try context.fetchCount(FetchDescriptor<Food>())
        #expect(count == 1)
    }

    @Test func yazioProductWithOneUnusedEanGetsThatBarcode() throws {
        let food = try OnlineFoodSaver(context: context)
            .saveOnline(yazioProduct(), eans: ["4001234567890", "4001234567890"])

        #expect(food.barcode == "4001234567890")
    }

    @Test func yazioProductWithTwoEansGetsNoBarcode() throws {
        let food = try OnlineFoodSaver(context: context)
            .saveOnline(yazioProduct(), eans: ["4001234567890", "4009876543210"])

        #expect(food.barcode == nil)
    }

    @Test func updatingFromSourceChangesFoodButNotPastEntries() throws {
        let saver = OnlineFoodSaver(context: context)
        let food = try saver.saveOnline(yazioProduct(kcal: 120))
        let entry = try DiaryRepository(context: context).log(
            food: food, quantity: 100, unit: .g, slot: .lunch,
            day: .now, origin: .search)
        #expect(entry.nutrientsSnapshot.kcal == 120)

        let newer = yazioProduct(kcal: 150)
        #expect(saver.hasNewerValues(food, comparedTo: newer))
        #expect(!saver.hasNewerValues(food, comparedTo: yazioProduct(kcal: 120)))

        try saver.updateFromSource(food, with: newer)

        #expect(food.nutrients.kcal == 150)
        #expect(entry.nutrientsSnapshot.kcal == 120)
        #expect(!saver.hasNewerValues(food, comparedTo: newer))
    }
}
