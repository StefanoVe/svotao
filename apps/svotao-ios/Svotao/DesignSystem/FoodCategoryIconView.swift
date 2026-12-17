import NutritionCore
import SwiftUI

/// The food's category icon at the leading edge of a diary row: a 20 pt template symbol in a 36 pt
/// rounded square. `name` is an asset name from `FoodIcons.xcassets` (see `FoodCategoryIcon`).
struct FoodCategoryIconView: View {
    let name: String

    var body: some View {
        Image("foodicon-\(name)")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 20, height: 20)
            .foregroundStyle(.secondary)
            .frame(width: 36, height: 36)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}
