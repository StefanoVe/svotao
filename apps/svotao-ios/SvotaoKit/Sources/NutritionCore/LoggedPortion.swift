import Foundation

public struct LoggedPortion: Sendable, Hashable {
    public var quantity: Double
    public var unit: QuantityUnit
    public var servingLabel: String?

    public init(quantity: Double, unit: QuantityUnit, servingLabel: String?) {
        self.quantity = quantity
        self.unit = unit
        self.servingLabel = servingLabel
    }

    public func isUsable(in servings: [Serving]) -> Bool {
        unit != .serving || servings.contains { $0.label == servingLabel }
    }
}
