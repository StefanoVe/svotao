import FoodLookup
import Foundation
import MealAssistant
import Testing

enum AssistantModelMove: Sendable {
    case stage(RequestStage, RequestStage), card(FoodCardState, FoodCardState), stageIsActive(RequestStage)

    var isAllowed: Bool {
        switch self {
        case let .stage(from, to): from.canMove(to: to)
        case let .card(from, to): from.canMove(to: to)
        case let .stageIsActive(stage): stage.isActive
        }
    }
}

private let assistantModelMoveRows: [Row<(move: AssistantModelMove, allowed: Bool)>] = [
    Row("choosing can move to estimating", (.stage(.choosing, .estimating), true)),
    Row("choosing can move to proposals", (.stage(.choosing, .proposals), true)),
    Row("estimating never goes back to choosing", (.stage(.estimating, .choosing), false)),
    Row("estimating never goes back to searching", (.stage(.estimating, .searching), false)),
    Row("proposals can start an estimate", (.stage(.proposals, .estimating), true)),
    Row("searching can enter deciding portions", (.stage(.searching, .decidingPortions), true)),
    Row("choosing can enter deciding portions", (.stage(.choosing, .decidingPortions), true)),
    Row("proposals can enter deciding portions", (.stage(.proposals, .decidingPortions), true)),
    Row("deciding portions leads to estimating", (.stage(.decidingPortions, .estimating), true)),
    Row("deciding portions leads to proposals", (.stage(.decidingPortions, .proposals), true)),
    Row("deciding portions never goes back to choosing", (.stage(.decidingPortions, .choosing), false)),
    Row("deciding portions never goes back to searching", (.stage(.decidingPortions, .searching), false)),
    Row("deciding portions never goes to logging", (.stage(.decidingPortions, .logging), false)),
    Row("deciding portions can fail", (.stage(.decidingPortions, .failed(.unreachable)), true)),
    Row("deciding portions can be cancelled", (.stage(.decidingPortions, .cancelled), true)),
    Row("deciding portions is active", (.stageIsActive(.decidingPortions), true)),
    Row("a proposed food can start an estimate as busy", (.card(.proposed, .busy), true)),
    Row("a proposed food cannot jump straight to estimate", (.card(.proposed, .estimate), false)),
    Row("alternatives can start an estimate as busy", (.card(.alternatives, .busy), true)),
    Row("an error food can start an estimate as busy", (.card(.error, .busy), true)),
    Row("a busy food ends in estimate", (.card(.busy, .estimate), true)),
    Row("a busy food ends in error", (.card(.busy, .error), true)),
    Row("a busy food never jumps to logged", (.card(.busy, .logged), false)),
    Row("an error food cannot jump straight to estimate", (.card(.error, .estimate), false)),
]

private let assistantModelPortionRows: [Row<(portion: RequestedPortion?, expectsPortion: Bool)>] = [
    Row("a food without a portion needs one", (nil, true)),
    Row("a food with a portion does not need one", (RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false), false)),
]

@Suite struct AssistantModelsTests {
    @Test(arguments: assistantModelMoveRows)
    func stageAndCardMovesFollowTheAllowedTable(_ row: Row<(move: AssistantModelMove, allowed: Bool)>) {
        #expect(row.value.move.isAllowed == row.value.allowed)
    }

    @Test(arguments: assistantModelPortionRows)
    func requestedFoodNeedsAPortionOnlyWhenItHasNone(_ row: Row<(portion: RequestedPortion?, expectsPortion: Bool)>) {
        let food = RequestedFood(index: 0, query: "pasta", displayName: "Pasta", portion: row.value.portion, meal: .lunch, day: Date(), origin: .text)
        #expect(food.needsPortion == row.value.expectsPortion && food.portion == row.value.portion)
    }
}
