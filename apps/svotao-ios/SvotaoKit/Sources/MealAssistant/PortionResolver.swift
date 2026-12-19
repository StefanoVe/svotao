import Foundation
import FoodLookup
import NutritionCore

public enum PortionResolver {
    public static func resolve(_ claimed: RequestedPortion, candidate: Candidate?) -> RequestedPortion {
        if let portion = servingPortion(
            quantity: claimed.quantity, unit: claimed.unit, assumed: claimed.portionAssumed, candidate: candidate)
        {
            return portion
        }
        guard isMassOrVolume(claimed.unit) else {
            return RequestedPortion(
                quantity: claimed.grams, unit: .g, grams: claimed.grams, portionAssumed: claimed.portionAssumed)
        }
        return RequestedPortion(
            quantity: claimed.quantity, unit: claimed.unit, grams: claimed.quantity,
            portionAssumed: claimed.portionAssumed)
    }

    public static func edited(quantity: Double, unit: PortionUnit, candidate: Candidate?) -> RequestedPortion? {
        if let portion = servingPortion(quantity: quantity, unit: unit, assumed: false, candidate: candidate) {
            return portion
        }
        guard isMassOrVolume(unit) else { return nil }
        return RequestedPortion(quantity: quantity, unit: unit, grams: quantity, portionAssumed: false)
    }

    private static func servingPortion(
        quantity: Double, unit: PortionUnit, assumed: Bool, candidate: Candidate?
    ) -> RequestedPortion? {
        guard
            unit == .serving || unit == .piece,
            let servings = candidate?.servings,
            !servings.isEmpty,
            let grams = QuantityConverter.amount(
                quantity: quantity, unit: .serving, servingLabel: nil, servings: servings)
        else { return nil }
        return RequestedPortion(quantity: quantity, unit: .serving, grams: grams, portionAssumed: assumed)
    }

    private static func isMassOrVolume(_ unit: PortionUnit) -> Bool {
        unit == .g || unit == .ml
    }
}
