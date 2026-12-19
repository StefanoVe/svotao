import Foundation
import FoodLookup
import MealAssistant
import NutritionCore
import Testing

private let cup = Serving(label: "vasetto", grams: 125)
private let fetta = Serving(label: "fetta", grams: 7)

private func decision(
    _ quantity: Double, _ unit: PortionUnit, grams: Double, servingUsed: String? = nil, assumed: Bool = true
) -> PortionDecision {
    PortionDecision(
        foodIndex: 0, quantity: quantity, unit: unit, grams: grams, servingUsed: servingUsed,
        portionAssumed: assumed, reason: "una porzione media")
}

@Suite struct PortionResolverTests {
    @Test func statedGramsAreTakenAsTheWeight() {
        #expect(PortionResolver.stated(quantity: 150, unit: .g) == RequestedPortion(quantity: 150, unit: .g, grams: 150, portionAssumed: false))
    }

    @Test func statedMillilitresUseGramsOneToOne() {
        #expect(PortionResolver.stated(quantity: 250, unit: .ml) == RequestedPortion(quantity: 250, unit: .ml, grams: 250, portionAssumed: false))
    }

    @Test func countedUnitsAreNeverStatedWithoutADecision() {
        #expect(PortionResolver.stated(quantity: 2, unit: .serving) == nil)
        #expect(PortionResolver.stated(quantity: 2, unit: .piece) == nil)
    }

    @Test func decisionWithAServingUsesTheRecordWeightNotClaudesGrams() {
        let applied = PortionResolver.apply(decision(2, .serving, grams: 15, servingUsed: "fetta", assumed: false), to: [fetta, cup])
        #expect(applied == RequestedPortion(quantity: 2, unit: .serving, grams: 14, portionAssumed: false, servingLabel: "fetta"))
    }

    @Test func servingLabelMatchesIgnoringCaseAndKeepsTheSentLabel() {
        let applied = PortionResolver.apply(decision(1, .serving, grams: 125, servingUsed: " VASETTO ", assumed: false), to: [cup])
        #expect(applied == RequestedPortion(quantity: 1, unit: .serving, grams: 125, portionAssumed: false, servingLabel: "vasetto"))
    }

    @Test func decisionWithAServingLabelThatIsNotThereAppliesNothing() {
        #expect(PortionResolver.apply(decision(1, .serving, grams: 7, servingUsed: "scatola", assumed: false), to: [fetta]) == nil)
    }

    @Test func gramDecisionWithoutAServingIsQuantityAsAnswered() {
        let applied = PortionResolver.apply(decision(150, .g, grams: 150.5, assumed: false), to: [])
        #expect(applied == RequestedPortion(quantity: 150, unit: .g, grams: 150, portionAssumed: false))
    }

    @Test func assumedCountedDecisionWithoutAServingKeepsItsGramsAndUnit() {
        let applied = PortionResolver.apply(decision(2, .piece, grams: 300), to: [])
        #expect(applied == RequestedPortion(quantity: 2, unit: .piece, grams: 300, portionAssumed: true))
    }

    @Test func perUnitWeightIsThePortionWeightOverItsQuantity() {
        let portion = RequestedPortion(quantity: 2, unit: .piece, grams: 300, portionAssumed: true)
        #expect(PortionResolver.perUnit(of: portion) == 150)
    }

    @Test func perUnitWeightIsMissingForAZeroQuantity() {
        let portion = RequestedPortion(quantity: 0, unit: .piece, grams: 0, portionAssumed: true)
        #expect(PortionResolver.perUnit(of: portion) == nil)
    }

    @Test func editedCountedPortionScalesByThePerUnitWeightAndIsNotAssumed() {
        let edited = PortionResolver.edited(quantity: 3, unit: .piece, perUnitGrams: 150)
        #expect(edited == RequestedPortion(quantity: 3, unit: .piece, grams: 450, portionAssumed: false))
    }

    @Test func editedGramsReplaceTheAmountAndClearTheAssumedFlag() {
        let edited = PortionResolver.edited(quantity: 200, unit: .g, perUnitGrams: nil)
        #expect(edited == RequestedPortion(quantity: 200, unit: .g, grams: 200, portionAssumed: false))
    }

    @Test func editedMillilitresUseGramsOneToOne() {
        let edited = PortionResolver.edited(quantity: 100, unit: .ml, perUnitGrams: nil)
        #expect(edited == RequestedPortion(quantity: 100, unit: .ml, grams: 100, portionAssumed: false))
    }

    @Test func editedCountedPortionWithoutAPerUnitWeightCannotBeResolved() {
        #expect(PortionResolver.edited(quantity: 2, unit: .piece, perUnitGrams: nil) == nil)
        #expect(PortionResolver.edited(quantity: 2, unit: .serving, perUnitGrams: nil) == nil)
    }

    @Test func editedValuesOutsideTheWeightLimitsAreRefused() {
        #expect(PortionResolver.edited(quantity: 0, unit: .g, perUnitGrams: nil) == nil)
        #expect(PortionResolver.edited(quantity: 5001, unit: .g, perUnitGrams: nil) == nil)
        #expect(PortionResolver.edited(quantity: 100, unit: .piece, perUnitGrams: 60) == nil)
    }

    @Test func editedGramsRecomputeTheValuesLive() {
        let edited = PortionResolver.edited(quantity: 200, unit: .g, perUnitGrams: nil)
        let values = Nutrients(kcal: 60, fat: 3, carbs: 5, protein: 4).forAmount(edited?.grams ?? 0)
        #expect(values.kcal == 120)
    }
}
