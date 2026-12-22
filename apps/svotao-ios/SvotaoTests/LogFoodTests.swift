import FoodLookup
import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct BarcodeOutcomeCase: CustomTestStringConvertible, Sendable {
    let label: String
    let eans: [String]
    let expectedBarcode: String?

    var testDescription: String { label }
}

private let barcodeOutcomeCases: [BarcodeOutcomeCase] = [
    BarcodeOutcomeCase(label: "one unused EAN gets that barcode", eans: ["4001234567890", "4001234567890"], expectedBarcode: "4001234567890"),
    BarcodeOutcomeCase(label: "two different EANs get no barcode", eans: ["4001234567890", "4009876543210"], expectedBarcode: nil),
]

@Suite @MainActor
struct LogFoodTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private func yazioProduct(id: String = "yazio-1", kcal: Double = 120) -> RemoteProduct {
        RemoteProduct(
            barcode: "", name: "Pane integrale", brand: "Forno", quantity: nil, servingSize: nil,
            servingGrams: nil, basis: .per100g,
            nutrients: Nutrients(kcal: kcal, fat: 2, carbs: 40, protein: 8),
            missingFields: [], source: .yazio, sourceProductId: id)
    }

    @Test func savingStoresSourceAndFetchTimeAndRepeatReturnsTheSameFood() throws {
        let saver = OnlineFoodSaver(context: context)
        let food = try saver.saveOnline(yazioProduct())

        #expect(food.sourceRaw == "yazio")
        #expect(food.sourceProductId == "yazio-1")
        #expect(food.sourceFetchedAt != nil)

        let again = try saver.saveOnline(yazioProduct())

        #expect(again.id == food.id)
        #expect(try context.fetchCount(FetchDescriptor<Food>()) == 1)
    }

    @Test(arguments: barcodeOutcomeCases)
    func eanListDecidesTheSavedBarcode(_ scenario: BarcodeOutcomeCase) throws {
        let food = try OnlineFoodSaver(context: context).saveOnline(yazioProduct(), eans: scenario.eans)

        #expect(food.barcode == scenario.expectedBarcode)
    }

    @Test func libraryCandidateCarriesTheLatestLoggedAmount() throws {
        let food = try OnlineFoodSaver(context: context).saveOnline(yazioProduct())
        let repository = DiaryRepository(context: context)
        let older = try repository.log(food: food, quantity: 100, unit: .g, slot: .lunch, day: .now, origin: .search)
        older.loggedAt = .now.addingTimeInterval(-86_400)
        let newer = try repository.log(food: food, quantity: 10, unit: .g, slot: .lunch, day: .now, origin: .search)
        newer.loggedAt = .now

        let candidate = LibrarySearchProvider.candidates(from: [food]).first

        #expect(candidate?.lastPortion == LoggedPortion(quantity: 10, unit: .g, servingLabel: nil))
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
