import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

@Suite struct CandidateSelectorTests {
    private let day = Date(timeIntervalSince1970: 0)

    private func candidate(
        _ name: String, _ provider: ProviderID = .openFoodFacts, productId: String,
        missing: Set<NutrientKey> = []
    ) -> Candidate {
        Candidate(
            provider: provider, name: name, productId: productId, basis: .per100g,
            nutrients: Nutrients(kcal: 500, fat: 20, carbs: 60, protein: 10),
            missingFields: missing)
    }

    private func food(
        _ query: String, candidates: [Candidate], rejected: Set<String> = []
    ) -> RequestedFood {
        RequestedFood(
            index: 0, query: query, displayName: query,
            portion: RequestedPortion(quantity: 100, unit: .g, grams: 100, portionAssumed: false),
            meal: .lunch, day: day, origin: .text, candidates: candidates, rejectedIds: rejected)
    }

    @Test func decisiveWhenTheOnlyExactNameMatchComesFirst() {
        let exact = candidate("Soffio", productId: "a")
        let other = candidate("Soffio al cioccolato", productId: "b")
        let decision = CandidateSelector.decide(for: food("soffio", candidates: [exact, other]))
        #expect(decision == .decided(exact))
    }

    @Test func decisiveWhenFirstIsLibraryPrefixMatchAndNextIsNotLibrary() {
        let library = candidate("Yogurt greco 0%", .library, productId: "lib-1")
        let online = candidate("Yogurt greco", productId: "off-1")
        let decision = CandidateSelector.decide(for: food("yogurt greco", candidates: [library, online]))
        #expect(decision == .decided(library))
    }

    @Test func decisiveWhenTheOnlyUsableRowIsAFoodWithoutAnyNextRow() {
        let single = candidate("Mela", productId: "m")
        let decision = CandidateSelector.decide(for: food("mela", candidates: [single]))
        #expect(decision == .decided(single))
    }

    @Test func ambiguousWhenTwoOnlineRowsShareTheExactName() {
        let fromOpenFoodFacts = candidate("Pane", productId: "off-pane")
        let fromYazio = candidate("Pane", .yazio, productId: "yazio-pane")
        let decision = CandidateSelector.decide(
            for: food("pane", candidates: [fromOpenFoodFacts, fromYazio]))
        #expect(decision == .needsChoice([fromOpenFoodFacts, fromYazio]))
    }

    @Test func libraryExactMatchIsDecisiveWhenTheNextRowIsOnline() {
        let fromLibrary = candidate("Pane", .library, productId: "lib-pane")
        let fromOnline = candidate("Pane", productId: "off-pane")
        let decision = CandidateSelector.decide(for: food("pane", candidates: [fromLibrary, fromOnline]))
        #expect(decision == .decided(fromLibrary))
    }

    @Test func ambiguousWhenTheFirstRowOnlyContainsTheQuery() {
        let loose = candidate("Crema al pistacchio", productId: "a")
        let looser = candidate("Biscotti al pistacchio", productId: "b")
        let decision = CandidateSelector.decide(for: food("pistacchio", candidates: [loose, looser]))
        #expect(decision == .needsChoice([loose, looser]))
    }

    @Test func rejectedCandidatesAreNeverChosenNorOffered() {
        let rejected = candidate("Soffio", productId: "rejected")
        let kept = candidate("Soffio pistacchio", productId: "kept")
        let decision = CandidateSelector.decide(
            for: food("soffio", candidates: [rejected, kept], rejected: [rejected.id]))
        #expect(decision == .needsChoice([kept]))
    }

    @Test func rejectedRowIsIgnoredWhenJudgingTheRest() {
        let rejected = candidate("Soffio", .library, productId: "rejected")
        let exactOnline = candidate("Soffio", productId: "online")
        let decision = CandidateSelector.decide(
            for: food("soffio", candidates: [rejected, exactOnline], rejected: [rejected.id]))
        #expect(decision == .decided(exactOnline))
    }

    @Test func rowsMissingAMacroAreNotUsable() {
        let incomplete = candidate("Soffio", productId: "a", missing: [.protein])
        let decision = CandidateSelector.decide(for: food("soffio", candidates: [incomplete]))
        #expect(decision == .noUsableCandidate)
    }

    @Test func rowsWithoutKcalAreNotUsableUnlessTheyAreZeroEnergyDrinks() {
        let noKcal = candidate("Soffio", productId: "a", missing: [.kcal])
        let zeroKcalWater = Candidate(
            provider: .openFoodFacts, name: "Acqua naturale", productId: "c", basis: .per100ml,
            nutrients: Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0), missingFields: [])
        let zeroKcalSoda = Candidate(
            provider: .openFoodFacts, name: "Soda", productId: "d", basis: .per100ml,
            nutrients: Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0), missingFields: [])
        #expect(CandidateSelector.decide(for: food("soffio", candidates: [noKcal])) == .noUsableCandidate)
        #expect(CandidateSelector.decide(for: food("acqua naturale", candidates: [zeroKcalWater])) == .decided(zeroKcalWater))
        #expect(CandidateSelector.decide(for: food("soda", candidates: [zeroKcalSoda])) == .noUsableCandidate)
    }

    @Test func noCandidatesMeansNoUsableCandidate() {
        #expect(CandidateSelector.decide(for: food("soffio", candidates: [])) == .noUsableCandidate)
    }

    @Test func choiceOffersAtMostTenUsableCandidates() {
        let many = (1...12).map { candidate("Pane integrale \($0)", productId: "p\($0)") }
        let decision = CandidateSelector.decide(for: food("pane", candidates: many))
        guard case let .needsChoice(options) = decision else {
            Issue.record("expected a choice round")
            return
        }
        #expect(options.count == 10)
        #expect(options == Array(many.prefix(10)))
    }

    @Test func claudeChoiceMustBeOneOfTheIdsSent() {
        let first = candidate("Pane", .library, productId: "lib")
        let second = candidate("Pane bianco", productId: "off")
        let options = [first, second]
        #expect(CandidateSelector.accept(claudeChoice: second.id, from: options) == second)
        #expect(CandidateSelector.accept(claudeChoice: "yazio:unknown", from: options) == nil)
        #expect(CandidateSelector.accept(claudeChoice: nil, from: options) == nil)
    }

    @Test func claudeCannotChooseARejectedCandidate() {
        let rejected = candidate("Pane", productId: "rejected")
        let kept = candidate("Pane bianco", productId: "kept")
        let options = CandidateSelector.decide(
            for: food("pane", candidates: [rejected, kept], rejected: [rejected.id]))
        guard case let .needsChoice(offered) = options else {
            Issue.record("expected a choice round")
            return
        }
        #expect(CandidateSelector.accept(claudeChoice: rejected.id, from: offered) == nil)
    }

    @Test func chosenValuesAreTheCandidateValuesScaledToThePortion() {
        let chosen = candidate("Pane", productId: "a")
        let values = CandidateSelector.scaledValues(of: chosen, grams: 150)
        #expect(values == chosen.nutrients.forAmount(150))
        #expect(values.kcal == 750)
    }

    @Test func alternativesFollowClaudesOrderThenRank() {
        let chosen = candidate("Pane A", productId: "a")
        let second = candidate("Pane B", productId: "b")
        let third = candidate("Pane C", productId: "c")
        let fourth = candidate("Pane D", productId: "d")
        var item = food("pane", candidates: [chosen, second, third, fourth])
        item.chosen = chosen
        item.alternativeOrder = [fourth.id, second.id]
        #expect(CandidateSelector.alternatives(for: item) == [fourth, second, third])
    }

    @Test func alternativesAreCappedAtFive() {
        let many = (1...8).map { candidate("Pane \($0)", productId: "p\($0)") }
        let alternatives = CandidateSelector.alternatives(for: food("pane", candidates: many))
        #expect(alternatives == Array(many.prefix(5)))
    }

    @Test func fewerThanThreeAlternativesReturnsWhatExists() {
        let two = [candidate("Pane A", productId: "a"), candidate("Pane B", productId: "b")]
        #expect(CandidateSelector.alternatives(for: food("pane", candidates: two)) == two)
    }

    @Test func rejectedAndChosenRowsAreNeverAlternatives() {
        let rejected = candidate("Pane A", productId: "rejected")
        let chosen = candidate("Pane B", productId: "chosen")
        let kept = candidate("Pane C", productId: "kept")
        var item = food("pane", candidates: [rejected, chosen, kept], rejected: [rejected.id])
        item.chosen = chosen
        item.alternativeOrder = [rejected.id]
        #expect(CandidateSelector.alternatives(for: item) == [kept])
    }

    @Test func unusableRowsAreNeverAlternatives() {
        let incomplete = candidate("Pane A", productId: "a", missing: [.protein])
        let kept = candidate("Pane B", productId: "b")
        #expect(CandidateSelector.alternatives(for: food("pane", candidates: [incomplete, kept])) == [kept])
    }
}
