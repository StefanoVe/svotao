import Foundation
import NutritionCore

public enum PortionLimits {
    public static let maxQuantity: Double = 5000
    public static let maxGrams: Double = 5000
    public static let reasonLength = 1...160
    public static let servingTolerance = 0.10
    public static let statedTolerance = 0.01
    public static let servingsSent = 8
    public static let servingLabelLength = 40
}

public struct PortionDecision: Equatable, Sendable {
    public let foodIndex: Int
    public let quantity: Double
    public let unit: PortionUnit
    public let grams: Double
    public let servingUsed: String?
    public let portionAssumed: Bool
    public let reason: String

    public init(
        foodIndex: Int, quantity: Double, unit: PortionUnit, grams: Double, servingUsed: String?,
        portionAssumed: Bool, reason: String
    ) {
        self.foodIndex = foodIndex
        self.quantity = quantity
        self.unit = unit
        self.grams = grams
        self.servingUsed = servingUsed
        self.portionAssumed = portionAssumed
        self.reason = reason
    }
}

public enum PortionFallback: Equatable, Sendable {
    case bridgeUnavailable
    case invalidAnswer
}
