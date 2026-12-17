import NutritionCore
import SwiftUI

/// Unique colour and icon per meal slot, shared by the meal cards and the daily kcal ring.
extension MealSlot {
    var tint: Color {
        switch self {
        case .breakfast: .yellow
        case .lunch: .teal
        case .dinner: .blue
        case .snack: .red
        }
    }

    var iconName: String {
        switch self {
        case .breakfast: "cup.and.saucer.fill"
        case .lunch: "fork.knife"
        case .dinner: "moon.stars.fill"
        case .snack: "carrot.fill"
        }
    }
}
