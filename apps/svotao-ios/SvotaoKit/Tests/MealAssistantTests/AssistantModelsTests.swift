import FoodLookup
import Foundation
import MealAssistant
import Testing

@Suite struct AssistantModelsTests {
    @Test func choosingCanMoveToEstimating() {
        #expect(RequestStage.choosing.canMove(to: .estimating))
        #expect(RequestStage.choosing.canMove(to: .proposals))
    }

    @Test func estimatingNeverGoesBackToChoosing() {
        #expect(!RequestStage.estimating.canMove(to: .choosing))
        #expect(!RequestStage.estimating.canMove(to: .searching))
    }

    @Test func proposalsCanStartAnEstimate() {
        #expect(RequestStage.proposals.canMove(to: .estimating))
    }

    @Test func proposedFoodCanStartAnEstimateAsBusy() {
        #expect(FoodCardState.proposed.canMove(to: .busy))
        #expect(!FoodCardState.proposed.canMove(to: .estimate))
    }

    @Test func alternativesAndErrorCanStartAnEstimateAsBusy() {
        #expect(FoodCardState.alternatives.canMove(to: .busy))
        #expect(FoodCardState.error.canMove(to: .busy))
    }

    @Test func busyFoodEndsInEstimateOrError() {
        #expect(FoodCardState.busy.canMove(to: .estimate))
        #expect(FoodCardState.busy.canMove(to: .error))
        #expect(!FoodCardState.busy.canMove(to: .logged))
    }

    @Test func errorFoodCannotJumpStraightToEstimate() {
        #expect(!FoodCardState.error.canMove(to: .estimate))
    }

    @Test func searchingChoosingAndProposalsCanEnterDecidingPortions() {
        #expect(RequestStage.searching.canMove(to: .decidingPortions))
        #expect(RequestStage.choosing.canMove(to: .decidingPortions))
        #expect(RequestStage.proposals.canMove(to: .decidingPortions))
    }

    @Test func decidingPortionsLeadsToEstimatingOrProposalsOnly() {
        #expect(RequestStage.decidingPortions.canMove(to: .estimating))
        #expect(RequestStage.decidingPortions.canMove(to: .proposals))
        #expect(!RequestStage.decidingPortions.canMove(to: .choosing))
        #expect(!RequestStage.decidingPortions.canMove(to: .searching))
        #expect(!RequestStage.decidingPortions.canMove(to: .logging))
    }

    @Test func decidingPortionsIsActiveAndCanFailOrBeCancelled() {
        #expect(RequestStage.decidingPortions.isActive)
        #expect(RequestStage.decidingPortions.canMove(to: .failed(.unreachable)))
        #expect(RequestStage.decidingPortions.canMove(to: .cancelled))
    }

    @Test func requestedFoodWithoutPortionNeedsOne() {
        let food = RequestedFood(
            index: 0, query: "panino kebab", displayName: "Panino kebab",
            portion: nil, meal: .dinner, day: Date(), origin: .text)
        #expect(food.needsPortion)
        #expect(food.portion == nil)
    }

    @Test func requestedFoodWithPortionDoesNotNeedOne() {
        let food = RequestedFood(
            index: 0, query: "pasta", displayName: "Pasta",
            portion: RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false),
            meal: .lunch, day: Date(), origin: .text)
        #expect(!food.needsPortion)
    }

    @Test func newFoodStartsWithoutReasonOrFallback() {
        let food = RequestedFood(
            index: 0, query: "pasta", displayName: "Pasta",
            portion: nil, meal: .lunch, day: Date(), origin: .text)
        #expect(food.portionReason == nil)
        #expect(food.portionFallback == nil)
    }
}
