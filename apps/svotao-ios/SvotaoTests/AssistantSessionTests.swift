import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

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

    @Test func removedFoodsAreLeftOutOfWhatIsLogged() {
        let foods = [
            food(index: 0, name: "Pane integrale"),
            food(index: 1, name: "Mela", state: .removed(previous: .proposed)),
            food(index: 2, name: "Yogurt"),
        ]

        let kept = AssistantSession.loggableFoods(foods)

        #expect(kept.map(\.index) == [0, 2])
    }

    @Test func removedFoodIsNotSavedToTheDiary() throws {
        let foods = [
            food(index: 0, name: "Pane integrale"),
            food(index: 1, name: "Mela", state: .removed(previous: .proposed)),
        ]

        _ = try AssistantLogger(context: context).log(AssistantSession.loggableFoods(foods))

        let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(entries.count == 1)
        #expect(entries.first?.food?.name == "Pane integrale")
    }

    @Test func nothingIsLoggableWhenEveryRowIsRemoved() {
        let foods = [
            food(index: 0, name: "Pane integrale", state: .removed(previous: .proposed)),
            food(index: 1, name: "Mela", state: .removed(previous: .proposed)),
        ]

        #expect(AssistantSession.loggableFoods(foods).isEmpty)
    }
}
