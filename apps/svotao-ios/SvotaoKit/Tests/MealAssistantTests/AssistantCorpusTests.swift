import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

private struct CorpusFood: Sendable {
    let name: String, provider: ProviderID, kcal: Double
    var unit = "piece"
    var grams: Double = 100
    var meal: String?
    var dayKind = "none"
    var servings: [Serving] = []

    var candidate: SearchCandidate {
        SearchCandidate(
            provider: provider, name: name, productId: name.lowercased().replacingOccurrences(of: " ", with: "-"),
            basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 12, carbs: 40, protein: 9), servings: servings)
    }

    var entry: [String: Any] {
        var entry = foodEntry(name, unit: unit, grams: grams, meal: meal, day: ["kind": dayKind], portionAssumed: true)
        if unit != "g" {
            entry["grams"] = NSNull()
        }
        return entry
    }

    func portion(at index: Int) -> PortionEntry {
        if let serving = servings.first {
            return PortionEntry(foodIndex: index, quantity: 1, unit: unit, grams: serving.grams, servingUsed: serving.label, reason: "una porzione di \(name)")
        }
        return PortionEntry(foodIndex: index, quantity: 1, unit: unit, grams: 120, reason: "una porzione media")
    }
}

private struct CorpusCase: Sendable {
    let sentence: String
    let foods: [CorpusFood]
}

private func single(_ sentence: String, _ food: CorpusFood) -> CorpusCase {
    CorpusCase(sentence: sentence, foods: [food])
}

private func lib(_ name: String, _ kcal: Double) -> CorpusFood { CorpusFood(name: name, provider: .library, kcal: kcal) }

private func off(_ name: String, _ kcal: Double) -> CorpusFood { CorpusFood(name: name, provider: .openFoodFacts, kcal: kcal) }

private func yaz(_ name: String, _ kcal: Double) -> CorpusFood { CorpusFood(name: name, provider: .yazio, kcal: kcal) }

private let corpus: [CorpusCase] = [
    single("un soffio pistacchio", yaz("Soffio Pistacchio", 520)),
    single("yogurt greco demo", lib("Yogurt Greco Demo", 97)),
    single("biscotti demo crema", off("Biscotti Demo Crema", 480)),
    single("pane demo integrale", lib("Pane Demo Integrale", 250)),
    single("riso demo basmati", yaz("Riso Demo Basmati", 350)),
    single("mela demo rossa", off("Mela Demo Rossa", 52)),
    single("formaggio demo stagionato", lib("Formaggio Demo Stagionato", 400)),
    single("cioccolato demo fondente", yaz("Cioccolato Demo Fondente", 590)),
    single("tonno demo naturale", off("Tonno Demo Naturale", 110)),
    single("muesli demo frutta", lib("Muesli Demo Frutta", 370)),
    CorpusCase(sentence: "pasta demo penne e sugo demo pomodoro", foods: [lib("Pasta Demo Penne", 355), off("Sugo Demo Pomodoro", 60)]),
    CorpusCase(sentence: "latte demo e cereali demo miele", foods: [yaz("Latte Demo Parzialmente", 46), lib("Cereali Demo Miele", 380)]),
    CorpusCase(sentence: "pollo demo arrosto con patate demo lesse", foods: [off("Pollo Demo Arrosto", 190), yaz("Patate Demo Lesse", 75)]),
    CorpusCase(sentence: "caffe demo espresso e zucchero demo bianco", foods: [lib("Caffe Demo Espresso", 2), off("Zucchero Demo Bianco", 400)]),
    CorpusCase(sentence: "hamburger demo di manzo e pane demo sesamo", foods: [yaz("Hamburger Demo Manzo", 250), lib("Pane Demo Sesamo", 290)]),
    single("salmone demo affumicato a cena", CorpusFood(name: "Salmone Demo Affumicato", provider: .library, kcal: 180, meal: "dinner")),
    single("kiwi demo verde di ieri", CorpusFood(name: "Kiwi Demo Verde", provider: .openFoodFacts, kcal: 61, dayKind: "yesterday")),
    single(
        "noci demo sgusciate",
        CorpusFood(
            name: "Noci Demo Sgusciate", provider: .yazio, kcal: 650, unit: "serving", grams: 30, servings: [Serving(label: "porzione", grams: 30)])),
    single("due uova demo fresche", lib("Uova Demo Fresche", 143)),
    single("fagioli demo borlotti in scatola", off("Fagioli Demo Borlotti", 90)),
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
            await harness.script(.respond(status: 200, body: chatResponseBody(answer: foodAnswer(item.foods.map(\.entry)))))
            await harness.script(.respond(status: 200,
                body: chatResponseBody(answer: portionsAnswer(item.foods.enumerated().map { $0.element.portion(at: $0.offset) }))))
            await drive(harness.clock, until: harness.run(item.sentence, meal: .lunch))
            let request = try #require(harness.engine.request)
            #expect((request.stage, request.failure, request.foods.count) == (.proposals, nil, item.foods.count), "\(item.sentence)")
            #expect(await harness.transport.requests.count == 2, "\(item.sentence)")
            #expect(await harness.transport.portionsCallCount() == 1, "\(item.sentence)")
            for (food, source) in zip(request.foods, item.foods) {
                let chosen = try #require(food.chosen, "\(item.sentence)")
                #expect(chosen == source.candidate, "\(item.sentence)")
                #expect((food.estimate, food.state, food.portion != nil) == (nil, .proposed, true), "\(item.sentence)")
                #expect(food.portion?.grams != 100, "\(item.sentence)")
                if let grams = food.portion?.grams {
                    #expect(CandidateSelector.scaledValues(of: chosen, grams: grams) == chosen.nutrients.forAmount(grams), "\(item.sentence)")
                }
                #expect(food.portion?.grams == source.portion(at: food.index).grams, "\(item.sentence)")
                #expect(food.meal == MealSlot(rawValue: source.meal ?? "lunch"), "\(item.sentence)")
                if source.dayKind == "yesterday" {
                    #expect(food.day == EngineFixture.calendar.startOfDay(for: EngineFixture.now.addingTimeInterval(-86_400)), "\(item.sentence)")
                }
            }
        }
    }
}
