import Foundation
import FoodLookup
import MealAssistant
import NutritionCore
import Testing

typealias StatedInput = (quantity: Double, unit: PortionUnit, expected: RequestedPortion?)
typealias ApplyInput = (decision: PortionDecision, servings: [Serving], expected: RequestedPortion?)
typealias PerUnitInput = (portion: RequestedPortion, expected: Double?)
typealias EditInput = (quantity: Double, unit: PortionUnit, perUnitGrams: Double?, expected: RequestedPortion?)

private let cup = Serving(label: "vasetto", grams: 125)
private let fetta = Serving(label: "fetta", grams: 7)

private func portionDecision(
    _ quantity: Double, _ unit: PortionUnit, grams: Double, servingUsed: String? = nil, assumed: Bool = true
) -> PortionDecision {
    PortionDecision(
        foodIndex: 0, quantity: quantity, unit: unit, grams: grams, servingUsed: servingUsed, portionAssumed: assumed, reason: "una porzione media")
}

private let statedRows: [Row<StatedInput>] = [
    Row("stated grams are the weight", (150, .g, RequestedPortion(quantity: 150, unit: .g, grams: 150, portionAssumed: false))),
    Row("stated millilitres use grams one to one", (250, .ml, RequestedPortion(quantity: 250, unit: .ml, grams: 250, portionAssumed: false))),
    Row("counted servings are never stated without a decision", (2, .serving, nil)),
    Row("counted pieces are never stated without a decision", (2, .piece, nil)),
]

private let applyRows: [Row<ApplyInput>] = [
    Row(
        "a served decision uses the record weight, not Claude's grams",
        (portionDecision(2, .serving, grams: 15, servingUsed: "fetta", assumed: false), [fetta, cup],
            RequestedPortion(quantity: 2, unit: .serving, grams: 14, portionAssumed: false, servingLabel: "fetta"))),
    Row(
        "a serving label matches ignoring case and keeps the sent label",
        (portionDecision(1, .serving, grams: 125, servingUsed: " VASETTO ", assumed: false), [cup],
            RequestedPortion(quantity: 1, unit: .serving, grams: 125, portionAssumed: false, servingLabel: "vasetto"))),
    Row(
        "a serving label that is not in the record applies nothing",
        (portionDecision(1, .serving, grams: 7, servingUsed: "scatola", assumed: false), [fetta], nil)),
    Row(
        "a gram decision without a serving is the quantity as answered",
        (portionDecision(150, .g, grams: 150.5, assumed: false), [], RequestedPortion(quantity: 150, unit: .g, grams: 150, portionAssumed: false))),
    Row(
        "an assumed counted decision without a serving keeps its grams and unit",
        (portionDecision(2, .piece, grams: 300), [], RequestedPortion(quantity: 2, unit: .piece, grams: 300, portionAssumed: true))),
]

private let perUnitRows: [Row<PerUnitInput>] = [
    Row("per-unit weight is the portion weight over its quantity", (RequestedPortion(quantity: 2, unit: .piece, grams: 300, portionAssumed: true), 150)),
    Row("per-unit weight is missing for a zero quantity", (RequestedPortion(quantity: 0, unit: .piece, grams: 0, portionAssumed: true), nil)),
]

private let editRows: [Row<EditInput>] = [
    Row(
        "an edited counted portion scales by the per-unit weight and is not assumed",
        (3, .piece, 150, RequestedPortion(quantity: 3, unit: .piece, grams: 450, portionAssumed: false))),
    Row(
        "edited grams replace the amount and clear the assumed flag",
        (200, .g, nil, RequestedPortion(quantity: 200, unit: .g, grams: 200, portionAssumed: false))),
    Row("edited millilitres use grams one to one", (100, .ml, nil, RequestedPortion(quantity: 100, unit: .ml, grams: 100, portionAssumed: false))),
    Row("an edited piece without a per-unit weight cannot be resolved", (2, .piece, nil, nil)),
    Row("an edited serving without a per-unit weight cannot be resolved", (2, .serving, nil, nil)),
    Row("zero grams are refused", (0, .g, nil, nil)),
    Row("grams above the limit are refused", (5001, .g, nil, nil)),
    Row("a piece whose total exceeds the limit is refused", (100, .piece, 60, nil)),
]

typealias GramEditInput = (grams: Double, portion: RequestedPortion, expected: RequestedPortion?)

private let gramEditRows: [Row<GramEditInput>] = [
    Row(
        "edited grams re-count a serving by its weight and keep the serving label",
        (45, RequestedPortion(quantity: 1, unit: .serving, grams: 30, portionAssumed: false, servingLabel: "fetta"),
            RequestedPortion(quantity: 1.5, unit: .serving, grams: 45, portionAssumed: false, servingLabel: "fetta"))),
    Row(
        "edited grams on a mass portion pass through as the amount",
        (120, RequestedPortion(quantity: 100, unit: .g, grams: 100, portionAssumed: true),
            RequestedPortion(quantity: 120, unit: .g, grams: 120, portionAssumed: false))),
    Row(
        "zero grams are refused for a counted portion",
        (0, RequestedPortion(quantity: 1, unit: .piece, grams: 30, portionAssumed: false), nil)),
    Row(
        "grams above the limit are refused for a counted portion",
        (PortionLimits.maxGrams + 1, RequestedPortion(quantity: 1, unit: .piece, grams: 30, portionAssumed: false), nil)),
    Row(
        "a counted portion without a per-unit weight cannot be edited by grams",
        (45, RequestedPortion(quantity: 0, unit: .piece, grams: 0, portionAssumed: true), nil)),
]

@Suite struct PortionResolverTests {
    @Test(arguments: gramEditRows) func gramEditsRecountTheNativeUnit(_ row: Row<GramEditInput>) {
        #expect(PortionResolver.editedByGrams(row.value.grams, from: row.value.portion) == row.value.expected)
    }

    @Test(arguments: statedRows) func statedPortionsAreTakenAsAnswered(_ row: Row<StatedInput>) {
        #expect(PortionResolver.stated(quantity: row.value.quantity, unit: row.value.unit) == row.value.expected)
    }

    @Test(arguments: applyRows) func decisionsApplyTheRecordAndTheAnswer(_ row: Row<ApplyInput>) {
        #expect(PortionResolver.apply(row.value.decision, to: row.value.servings) == row.value.expected)
    }

    @Test(arguments: perUnitRows) func perUnitWeightFollowsThePortion(_ row: Row<PerUnitInput>) {
        #expect(PortionResolver.perUnit(of: row.value.portion) == row.value.expected)
    }

    @Test(arguments: editRows) func editedPortionsAreScaledOrRefused(_ row: Row<EditInput>) {
        #expect(PortionResolver.edited(quantity: row.value.quantity, unit: row.value.unit, perUnitGrams: row.value.perUnitGrams) == row.value.expected)
    }
}
