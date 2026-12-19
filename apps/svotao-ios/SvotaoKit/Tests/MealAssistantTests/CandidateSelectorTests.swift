import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

typealias DecisionInput = (query: String, candidates: [Candidate], rejected: Set<String>, expected: CandidateDecision)
typealias ChoiceInput = (options: [Candidate], choice: String?, expected: Candidate?)
typealias AlternativesInput = (candidates: [Candidate], rejected: Set<String>, chosen: Candidate?, order: [String], expected: [Candidate])

private let selectorDay = Date(timeIntervalSince1970: 0)

private func selectorCandidate(_ name: String, _ provider: ProviderID = .openFoodFacts, productId: String, missing: Set<NutrientKey> = []) -> Candidate {
    Candidate(
        provider: provider, name: name, productId: productId, basis: .per100g,
        nutrients: Nutrients(kcal: 500, fat: 20, carbs: 60, protein: 10), missingFields: missing)
}

private func selectorFood(_ query: String, candidates: [Candidate], rejected: Set<String> = []) -> RequestedFood {
    RequestedFood(
        index: 0, query: query, displayName: query, portion: RequestedPortion(quantity: 100, unit: .g, grams: 100, portionAssumed: false),
        meal: .lunch, day: selectorDay, origin: .text, candidates: candidates, rejectedIds: rejected)
}

private func panes(_ count: Int) -> [Candidate] {
    (1...count).map { selectorCandidate("Pane \($0)", productId: "p\($0)") }
}

private func decision(
    _ label: String, _ query: String, _ candidates: [Candidate], rejected: Set<String> = [], _ expected: CandidateDecision
) -> Row<DecisionInput> {
    Row(label, (query, candidates, rejected, expected))
}

private let decisionRows: [Row<DecisionInput>] = {
    let exact = selectorCandidate("Soffio", productId: "a")
    let otherSoffio = selectorCandidate("Soffio al cioccolato", productId: "b")
    let library = selectorCandidate("Yogurt greco 0%", .library, productId: "lib-1")
    let onlineYogurt = selectorCandidate("Yogurt greco", productId: "off-1")
    let single = selectorCandidate("Mela", productId: "m")
    let openFoodFactsPane = selectorCandidate("Pane", productId: "off-pane")
    let yazioPane = selectorCandidate("Pane", .yazio, productId: "yazio-pane")
    let libraryPane = selectorCandidate("Pane", .library, productId: "lib-pane")
    let onlinePane = selectorCandidate("Pane", productId: "off-pane")
    let loose = selectorCandidate("Crema al pistacchio", productId: "a")
    let looser = selectorCandidate("Biscotti al pistacchio", productId: "b")
    let rejectedSoffio = selectorCandidate("Soffio", productId: "rejected")
    let keptSoffio = selectorCandidate("Soffio pistacchio", productId: "kept")
    let rejectedLibrarySoffio = selectorCandidate("Soffio", .library, productId: "rejected")
    let onlineSoffio = selectorCandidate("Soffio", productId: "online")
    return [
        decision("decisive when the only exact name match comes first", "soffio", [exact, otherSoffio], .decided(exact)),
        decision("decisive when a library prefix match precedes an online row", "yogurt greco", [library, onlineYogurt], .decided(library)),
        decision("decisive when the only usable row has no next row", "mela", [single], .decided(single)),
        decision("ambiguous when two online rows share the exact name", "pane", [openFoodFactsPane, yazioPane], .needsChoice([openFoodFactsPane, yazioPane])),
        decision("library exact match is decisive when the next row is online", "pane", [libraryPane, onlinePane], .decided(libraryPane)),
        decision("ambiguous when the first row only contains the query", "pistacchio", [loose, looser], .needsChoice([loose, looser])),
        decision(
            "rejected candidates are never chosen nor offered", "soffio", [rejectedSoffio, keptSoffio], rejected: [rejectedSoffio.id],
            .needsChoice([keptSoffio])),
        decision(
            "rejected row is ignored when judging the rest", "soffio", [rejectedLibrarySoffio, onlineSoffio], rejected: [rejectedLibrarySoffio.id],
            .decided(onlineSoffio)),
    ]
}()

private let usabilityRows: [Row<DecisionInput>] = {
    let incomplete = selectorCandidate("Soffio", productId: "a", missing: [.protein])
    let noKcal = selectorCandidate("Soffio", productId: "a", missing: [.kcal])
    let zeroEnergy = Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0)
    let water = Candidate(provider: .openFoodFacts, name: "Acqua naturale", productId: "c", basis: .per100ml, nutrients: zeroEnergy, missingFields: [])
    let soda = Candidate(provider: .openFoodFacts, name: "Soda", productId: "d", basis: .per100ml, nutrients: zeroEnergy, missingFields: [])
    return [
        decision("a row missing a macro is not usable", "soffio", [incomplete], .noUsableCandidate),
        decision("a row without kcal is not usable", "soffio", [noKcal], .noUsableCandidate),
        decision("zero-energy water is usable", "acqua naturale", [water], .decided(water)),
        decision("zero-energy soda without kcal is not usable", "soda", [soda], .noUsableCandidate),
        decision("no candidates means no usable candidate", "soffio", [], .noUsableCandidate),
    ]
}()

private let choiceRows: [Row<ChoiceInput>] = {
    let first = selectorCandidate("Pane", .library, productId: "lib")
    let second = selectorCandidate("Pane bianco", productId: "off")
    let rejected = selectorCandidate("Pane", productId: "rejected")
    return [
        Row("an id from the offered options is accepted", ([first, second], second.id, second)),
        Row("an unknown id is refused", ([first, second], "yazio:unknown", nil)),
        Row("no choice is refused", ([first, second], nil, nil)),
        Row("a rejected candidate that was not offered is refused", ([second], rejected.id, nil)),
    ]
}()

private let alternativesRows: [Row<AlternativesInput>] = {
    let chosen = selectorCandidate("Pane A", productId: "a")
    let second = selectorCandidate("Pane B", productId: "b")
    let third = selectorCandidate("Pane C", productId: "c")
    let fourth = selectorCandidate("Pane D", productId: "d")
    let rejected = selectorCandidate("Pane A", productId: "rejected")
    let chosenB = selectorCandidate("Pane B", productId: "chosen")
    let kept = selectorCandidate("Pane C", productId: "kept")
    let incomplete = selectorCandidate("Pane A", productId: "a", missing: [.protein])
    let keptB = selectorCandidate("Pane B", productId: "b")
    let eight = panes(8)
    return [
        Row("Claude's order goes first, then the rank", ([chosen, second, third, fourth], [], chosen, [fourth.id, second.id], [fourth, second, third])),
        Row("alternatives are capped at five", (eight, [], nil, [], Array(eight.prefix(5)))),
        Row("fewer than three alternatives returns what exists", ([chosen, second], [], nil, [], [chosen, second])),
        Row(
            "rejected and chosen rows are never alternatives", ([rejected, chosenB, kept], [rejected.id], chosenB, [rejected.id], [kept])),
        Row("unusable rows are never alternatives", ([incomplete, keptB], [], nil, [], [keptB])),
    ]
}()

@Suite struct CandidateSelectorTests {
    @Test(arguments: decisionRows) func decisionFollowsTheRowsAndTheRejections(_ row: Row<DecisionInput>) {
        let food = selectorFood(row.value.query, candidates: row.value.candidates, rejected: row.value.rejected)
        #expect(CandidateSelector.decide(for: food) == row.value.expected)
    }

    @Test(arguments: usabilityRows) func usabilityDecidesWhichRowsCanBeLogged(_ row: Row<DecisionInput>) {
        #expect(CandidateSelector.decide(for: selectorFood(row.value.query, candidates: row.value.candidates)) == row.value.expected)
    }

    @Test(arguments: choiceRows) func claudeChoiceIsAcceptedOnlyFromTheOfferedIds(_ row: Row<ChoiceInput>) {
        #expect(CandidateSelector.accept(claudeChoice: row.value.choice, from: row.value.options) == row.value.expected)
    }

    @Test func choiceOffersAtMostTenUsableCandidates() {
        let many = panes(12)
        guard case let .needsChoice(options) = CandidateSelector.decide(for: selectorFood("pane", candidates: many)) else {
            Issue.record("expected a choice round")
            return
        }
        #expect(options.count == 10)
        #expect(options == Array(many.prefix(10)))
    }

    @Test func chosenValuesAreTheCandidateValuesScaledToThePortion() {
        let chosen = selectorCandidate("Pane", productId: "a")
        let values = CandidateSelector.scaledValues(of: chosen, grams: 150)
        #expect(values == chosen.nutrients.forAmount(150))
        #expect(values.kcal == 750)
    }

    @Test(arguments: alternativesRows) func alternativesFollowClaudesOrderThenRankAndSkipRejectedAndUnusable(_ row: Row<AlternativesInput>) {
        var item = selectorFood("pane", candidates: row.value.candidates, rejected: row.value.rejected)
        item.chosen = row.value.chosen
        item.alternativeOrder = row.value.order
        #expect(CandidateSelector.alternatives(for: item) == row.value.expected)
    }
}
