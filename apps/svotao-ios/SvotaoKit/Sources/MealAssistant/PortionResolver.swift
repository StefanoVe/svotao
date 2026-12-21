import Foundation
import NutritionCore

public enum PortionResolver {
    public static func stated(quantity: Double, unit: PortionUnit) -> RequestedPortion? {
        guard isMassOrVolume(unit) else { return nil }
        return RequestedPortion(quantity: quantity, unit: unit, grams: quantity, portionAssumed: false)
    }

    public static func apply(_ decision: PortionDecision, to servings: [Serving]) -> RequestedPortion? {
        guard let servingUsed = decision.servingUsed else {
            return RequestedPortion(
                quantity: decision.quantity, unit: decision.unit,
                grams: isMassOrVolume(decision.unit) ? decision.quantity : decision.grams,
                portionAssumed: decision.portionAssumed)
        }
        let wanted = normalizedLabel(servingUsed)
        let matches = servings.filter { normalizedLabel($0.label) == wanted }
        guard let serving = matches.first else { return nil }
        return RequestedPortion(
            quantity: decision.quantity, unit: .serving, grams: decision.quantity * serving.grams,
            portionAssumed: decision.portionAssumed, servingLabel: serving.label)
    }

    public static func perUnit(of portion: RequestedPortion) -> Double? {
        guard portion.quantity > 0 else { return nil }
        return portion.grams / portion.quantity
    }

    public static func edited(quantity: Double, unit: PortionUnit, perUnitGrams: Double?) -> RequestedPortion? {
        guard quantity > 0, quantity <= PortionLimits.maxQuantity else { return nil }
        if isMassOrVolume(unit) {
            return RequestedPortion(quantity: quantity, unit: unit, grams: quantity, portionAssumed: false)
        }
        guard let perUnitGrams, perUnitGrams > 0 else { return nil }
        let grams = quantity * perUnitGrams
        guard grams <= PortionLimits.maxGrams else { return nil }
        return RequestedPortion(quantity: quantity, unit: unit, grams: grams, portionAssumed: false)
    }

    public static func editedByGrams(_ grams: Double, from portion: RequestedPortion) -> RequestedPortion? {
        guard grams > 0, grams <= PortionLimits.maxGrams else { return nil }
        if isMassOrVolume(portion.unit) {
            return RequestedPortion(quantity: grams, unit: portion.unit, grams: grams, portionAssumed: false)
        }
        guard let perUnitGrams = perUnit(of: portion), perUnitGrams > 0 else { return nil }
        return RequestedPortion(
            quantity: grams / perUnitGrams, unit: portion.unit, grams: grams, portionAssumed: false,
            servingLabel: portion.servingLabel)
    }

    private static func normalizedLabel(_ label: String) -> String {
        label.lowercased().filter { !$0.isWhitespace }
    }

    private static func isMassOrVolume(_ unit: PortionUnit) -> Bool {
        unit == .g || unit == .ml
    }
}
