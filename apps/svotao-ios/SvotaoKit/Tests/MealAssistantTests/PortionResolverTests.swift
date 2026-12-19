import Foundation
import FoodLookup
import MealAssistant
import NutritionCore
import Testing

private func candidate(servings: [Serving] = []) -> Candidate {
    SearchCandidate(
        provider: .library, name: "Yogurt", productId: "yogurt-1", basis: .per100g,
        nutrients: Nutrients(kcal: 60, fat: 3, carbs: 5, protein: 4), servings: servings)
}

private func claimed(_ quantity: Double, _ unit: PortionUnit, grams: Double, assumed: Bool = true) -> RequestedPortion {
    RequestedPortion(quantity: quantity, unit: unit, grams: grams, portionAssumed: assumed)
}

private let cup = Serving(label: "vasetto", grams: 125)

@Suite struct PortionResolverTests {
    @Test func gramsAreLoggedAsClaimed() {
        let resolved = PortionResolver.resolve(claimed(150, .g, grams: 150, assumed: false), candidate: candidate())
        #expect(resolved == RequestedPortion(quantity: 150, unit: .g, grams: 150, portionAssumed: false))
    }

    @Test func millilitresOnAGramBasisFoodUseGramsOneToOne() {
        let resolved = PortionResolver.resolve(claimed(250, .ml, grams: 260), candidate: candidate())
        #expect(resolved == RequestedPortion(quantity: 250, unit: .ml, grams: 250, portionAssumed: true))
    }

    @Test func servingUsesTheCandidatesOwnServingNotClaudesGrams() {
        let resolved = PortionResolver.resolve(claimed(2, .serving, grams: 80), candidate: candidate(servings: [cup]))
        #expect(resolved == RequestedPortion(quantity: 2, unit: .serving, grams: 250, portionAssumed: true))
    }

    @Test func pieceWithACandidateServingIsLoggedAsServings() {
        let resolved = PortionResolver.resolve(claimed(3, .piece, grams: 90), candidate: candidate(servings: [Serving(label: "biscotto", grams: 30)]))
        #expect(resolved == RequestedPortion(quantity: 3, unit: .serving, grams: 90, portionAssumed: true))
    }

    @Test func servingWithoutCandidateServingFallsBackToClaudesGrams() {
        let resolved = PortionResolver.resolve(claimed(2, .serving, grams: 110), candidate: candidate())
        #expect(resolved == RequestedPortion(quantity: 110, unit: .g, grams: 110, portionAssumed: true))
    }

    @Test func pieceWithoutCandidateServingFallsBackToClaudesGrams() {
        let resolved = PortionResolver.resolve(claimed(2, .piece, grams: 110), candidate: nil)
        #expect(resolved == RequestedPortion(quantity: 110, unit: .g, grams: 110, portionAssumed: true))
    }

    @Test func assumedPortionStaysAssumedAndIsNotAnEstimate() {
        let resolved = PortionResolver.resolve(claimed(120, .g, grams: 120, assumed: true), candidate: candidate())
        #expect(resolved.portionAssumed)
    }

    @Test func userEditReplacesThePortionAndClearsTheAssumedFlag() {
        let edited = PortionResolver.edited(quantity: 200, unit: .g, candidate: candidate())
        #expect(edited == RequestedPortion(quantity: 200, unit: .g, grams: 200, portionAssumed: false))
    }

    @Test func userEditInMillilitresUsesGramsOneToOne() {
        let edited = PortionResolver.edited(quantity: 100, unit: .ml, candidate: candidate())
        #expect(edited == RequestedPortion(quantity: 100, unit: .ml, grams: 100, portionAssumed: false))
    }

    @Test func userEditInServingsUsesTheCandidatesServing() {
        let edited = PortionResolver.edited(quantity: 3, unit: .serving, candidate: candidate(servings: [cup]))
        #expect(edited == RequestedPortion(quantity: 3, unit: .serving, grams: 375, portionAssumed: false))
    }

    @Test func userEditInPiecesWithoutAServingCannotBeResolved() {
        #expect(PortionResolver.edited(quantity: 2, unit: .piece, candidate: candidate()) == nil)
    }

    @Test func editedGramsRecomputeTheValuesLive() {
        let edited = PortionResolver.edited(quantity: 200, unit: .g, candidate: candidate())
        let values = candidate().nutrients.forAmount(edited?.grams ?? 0)
        #expect(values.kcal == 120)
    }
}
