import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

private struct CorpusFood: Sendable {
    let name: String
    let provider: ProviderID
    let kcal: Double
    var unit = "piece"
    var grams: Double = 100
    var meal: String?
    var dayKind = "none"
    var portionAssumed = true
    var servings: [Serving] = []

    var candidate: SearchCandidate {
        SearchCandidate(
            provider: provider, name: name,
            productId: name.lowercased().replacingOccurrences(of: " ", with: "-"),
            basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 12, carbs: 40, protein: 9), servings: servings)
    }

    var entry: [String: Any] {
        var entry = foodEntry(
            name, unit: unit, grams: grams, meal: meal, day: ["kind": dayKind], portionAssumed: portionAssumed)
        if unit != "g" {
            entry["grams"] = NSNull()
        }
        return entry
    }

    func portion(at index: Int) -> PortionEntry {
        if let serving = servings.first {
            return PortionEntry(
                foodIndex: index, quantity: 1, unit: unit, grams: serving.grams, servingUsed: serving.label,
                reason: "una porzione di \(name)")
        }
        return PortionEntry(foodIndex: index, quantity: 1, unit: unit, grams: 120, reason: "una porzione media")
    }
}

private struct CorpusCase: Sendable {
    let sentence: String
    let foods: [CorpusFood]
}

private let corpus: [CorpusCase] = [
    CorpusCase(sentence: "un soffio pistacchio", foods: [CorpusFood(name: "Soffio Pistacchio", provider: .yazio, kcal: 520)]),
    CorpusCase(sentence: "yogurt greco demo", foods: [CorpusFood(name: "Yogurt Greco Demo", provider: .library, kcal: 97)]),
    CorpusCase(sentence: "biscotti demo crema", foods: [CorpusFood(name: "Biscotti Demo Crema", provider: .openFoodFacts, kcal: 480)]),
    CorpusCase(sentence: "pane demo integrale", foods: [CorpusFood(name: "Pane Demo Integrale", provider: .library, kcal: 250)]),
    CorpusCase(sentence: "riso demo basmati", foods: [CorpusFood(name: "Riso Demo Basmati", provider: .yazio, kcal: 350)]),
    CorpusCase(sentence: "mela demo rossa", foods: [CorpusFood(name: "Mela Demo Rossa", provider: .openFoodFacts, kcal: 52)]),
    CorpusCase(sentence: "formaggio demo stagionato", foods: [CorpusFood(name: "Formaggio Demo Stagionato", provider: .library, kcal: 400)]),
    CorpusCase(sentence: "cioccolato demo fondente", foods: [CorpusFood(name: "Cioccolato Demo Fondente", provider: .yazio, kcal: 590)]),
    CorpusCase(sentence: "tonno demo naturale", foods: [CorpusFood(name: "Tonno Demo Naturale", provider: .openFoodFacts, kcal: 110)]),
    CorpusCase(sentence: "muesli demo frutta", foods: [CorpusFood(name: "Muesli Demo Frutta", provider: .library, kcal: 370)]),
    CorpusCase(sentence: "pasta demo penne e sugo demo pomodoro", foods: [
        CorpusFood(name: "Pasta Demo Penne", provider: .library, kcal: 355),
        CorpusFood(name: "Sugo Demo Pomodoro", provider: .openFoodFacts, kcal: 60),
    ]),
    CorpusCase(sentence: "latte demo e cereali demo miele", foods: [
        CorpusFood(name: "Latte Demo Parzialmente", provider: .yazio, kcal: 46),
        CorpusFood(name: "Cereali Demo Miele", provider: .library, kcal: 380),
    ]),
    CorpusCase(sentence: "pollo demo arrosto con patate demo lesse", foods: [
        CorpusFood(name: "Pollo Demo Arrosto", provider: .openFoodFacts, kcal: 190),
        CorpusFood(name: "Patate Demo Lesse", provider: .yazio, kcal: 75),
    ]),
    CorpusCase(sentence: "caffe demo espresso e zucchero demo bianco", foods: [
        CorpusFood(name: "Caffe Demo Espresso", provider: .library, kcal: 2),
        CorpusFood(name: "Zucchero Demo Bianco", provider: .openFoodFacts, kcal: 400),
    ]),
    CorpusCase(sentence: "hamburger demo di manzo e pane demo sesamo", foods: [
        CorpusFood(name: "Hamburger Demo Manzo", provider: .yazio, kcal: 250),
        CorpusFood(name: "Pane Demo Sesamo", provider: .library, kcal: 290),
    ]),
    CorpusCase(sentence: "salmone demo affumicato a cena", foods: [
        CorpusFood(name: "Salmone Demo Affumicato", provider: .library, kcal: 180, meal: "dinner"),
    ]),
    CorpusCase(sentence: "kiwi demo verde di ieri", foods: [
        CorpusFood(name: "Kiwi Demo Verde", provider: .openFoodFacts, kcal: 61, dayKind: "yesterday"),
    ]),
    CorpusCase(sentence: "noci demo sgusciate", foods: [
        CorpusFood(
            name: "Noci Demo Sgusciate", provider: .yazio, kcal: 650, unit: "serving", grams: 30,
            portionAssumed: true, servings: [Serving(label: "porzione", grams: 30)]),
    ]),
    CorpusCase(sentence: "due uova demo fresche", foods: [
        CorpusFood(name: "Uova Demo Fresche", provider: .library, kcal: 143),
    ]),
    CorpusCase(sentence: "fagioli demo borlotti in scatola", foods: [
        CorpusFood(name: "Fagioli Demo Borlotti", provider: .openFoodFacts, kcal: 90),
    ]),
]

@MainActor
@Suite struct AssistantCorpusTests {
    @Test func twentyStubbedRequestsLogTheChosenValuesWithoutEstimates() async throws {
        #expect(corpus.count == 20)
        #expect(corpus.filter { $0.foods.count == 1 }.count == 15)
        #expect(corpus.filter { $0.foods.count == 2 }.count == 5)

        for item in corpus {
            let harness = EngineHarness(
                library: item.foods.filter { $0.provider == .library }.map(\.candidate),
                openFoodFacts: item.foods.filter { $0.provider == .openFoodFacts }.map(\.candidate),
                yazio: item.foods.filter { $0.provider == .yazio }.map(\.candidate))
            await harness.answer(chatResponseBody(answer: foodAnswer(item.foods.map(\.entry))))
            await harness.answer(chatResponseBody(answer: portionsAnswer(
                item.foods.enumerated().map { $0.element.portion(at: $0.offset) })))
            let task = harness.run(item.sentence, meal: .lunch)
            await drive(harness.clock, until: task)

            let request = try #require(harness.engine.request)
            #expect(request.stage == .proposals, "\(item.sentence)")
            #expect(request.failure == nil, "\(item.sentence)")
            #expect(request.foods.count == item.foods.count, "\(item.sentence)")
            #expect(await harness.transport.requests.count == 2, "\(item.sentence)")
            #expect(await harness.transport.portionsCallCount() == 1, "\(item.sentence)")

            for (food, source) in zip(request.foods, item.foods) {
                let chosen = try #require(food.chosen, "\(item.sentence)")
                #expect(chosen == source.candidate, "\(item.sentence)")
                #expect(food.estimate == nil, "\(item.sentence)")
                #expect(food.state == .proposed, "\(item.sentence)")
                #expect(food.portion != nil, "\(item.sentence)")
                #expect(food.portion?.grams != 100, "\(item.sentence)")
                if let grams = food.portion?.grams {
                    #expect(
                        CandidateSelector.scaledValues(of: chosen, grams: grams)
                            == chosen.nutrients.forAmount(grams),
                        "\(item.sentence)")
                }
                if let portionGrams = food.portion?.grams {
                    #expect(portionGrams == source.portion(at: food.index).grams, "\(item.sentence)")
                }
                if let named = source.meal {
                    #expect(food.meal == MealSlot(rawValue: named), "\(item.sentence)")
                } else {
                    #expect(food.meal == .lunch, "\(item.sentence)")
                }
                if source.dayKind == "yesterday" {
                    #expect(food.day == EngineFixture.calendar.startOfDay(for: EngineFixture.now.addingTimeInterval(-86_400)), "\(item.sentence)")
                }
            }
        }
    }
}
