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
}
