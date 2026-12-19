import NutritionCore
import SwiftUI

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
