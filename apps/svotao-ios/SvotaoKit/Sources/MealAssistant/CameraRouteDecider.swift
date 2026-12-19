import Foundation

public enum CameraRoute: Equatable, Sendable {
    case barcode
    case labelTable
    case claude
    case notRecognised
}

public enum CameraRouteDecider {
    public static func decide(
        validBarcode: Bool, isNutritionTable: Bool, assistantAvailable: Bool, forcedClaude: Bool
    ) -> CameraRoute {
        if forcedClaude {
            return claudeOrNotRecognised(assistantAvailable: assistantAvailable)
        }
        if validBarcode {
            return .barcode
        }
        if isNutritionTable {
            return .labelTable
        }
        return claudeOrNotRecognised(assistantAvailable: assistantAvailable)
    }

    private static func claudeOrNotRecognised(assistantAvailable: Bool) -> CameraRoute {
        assistantAvailable ? .claude : .notRecognised
    }
}
