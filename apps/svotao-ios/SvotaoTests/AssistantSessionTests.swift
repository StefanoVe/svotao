import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct AssistantSessionFilterCase: CustomTestStringConvertible, Sendable {
    let label: String
    let removedIndexes: Set<Int>
    let expectedKept: [Int]

    var testDescription: String { label }
}

private let sessionFoodNames = ["Pane integrale", "Mela", "Yogurt"]

private let filterCases: [AssistantSessionFilterCase] = [
    AssistantSessionFilterCase(label: "removed food is left out", removedIndexes: [1], expectedKept: [0, 2]),
    AssistantSessionFilterCase(label: "every removed food leaves nothing to log", removedIndexes: [0, 1, 2], expectedKept: []),
    AssistantSessionFilterCase(label: "nothing removed keeps every food", removedIndexes: [], expectedKept: [0, 1, 2]),
]

@Suite @MainActor
struct AssistantSessionTests {
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private func candidate(name: String) -> Candidate {
        Candidate(
            provider: .openFoodFacts, name: name, brand: "Forno", barcode: nil, productId: name,
            basis: .per100g, nutrients: Nutrients(kcal: 120, fat: 2, carbs: 40, protein: 8),
            missingFields: [])
    }

    private func food(index: Int, name: String, state: FoodCardState = .proposed) -> RequestedFood {
        RequestedFood(
            index: index, query: name, displayName: name,
            portion: RequestedPortion(quantity: 100, unit: .g, grams: 100, portionAssumed: false),
            meal: .lunch, day: today, origin: .text, chosen: candidate(name: name), state: state)
    }

    @Test(arguments: filterCases)
    func onlyFoodsNotRemovedAreLoggedToTheDiary(_ scenario: AssistantSessionFilterCase) throws {
        let foods = sessionFoodNames.indices.map { index in
            food(
                index: index, name: sessionFoodNames[index],
                state: scenario.removedIndexes.contains(index) ? .removed(previous: .proposed) : .proposed)
        }

        let kept = AssistantSession.loggableFoods(foods)
        #expect(kept.map(\.index) == scenario.expectedKept)

        _ = try AssistantLogger(context: context).log(kept)

        let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(entries.compactMap { $0.food?.name }.sorted() == scenario.expectedKept.map { sessionFoodNames[$0] }.sorted())
    }
}
