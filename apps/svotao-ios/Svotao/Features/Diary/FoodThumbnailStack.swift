import NutritionCore
import SwiftUI

struct FoodThumbnailStack: View {
    private static var palette: [Color] {
        [.pink, .brown, .cyan, .mint, .indigo, .gray]
    }

    let thumbnails: [ThumbnailItem]
    let overflowCount: Int

    @ScaledMetric(relativeTo: .footnote) private var scaledDiameter: CGFloat = 28
    private var diameter: CGFloat { min(scaledDiameter, 44) }

    private var overlap: CGFloat { diameter * 0.3 }

    var body: some View {
        if thumbnails.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: -overlap) {
                ForEach(Array(thumbnails.enumerated()), id: \.offset) { _, item in
                    disc(for: item)
                }
                if overflowCount > 0 {
                    overflowDisc
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityHidden(true)
        }
    }

    private func disc(for item: ThumbnailItem) -> some View {
        let colour = Self.palette[item.monogram.paletteIndex % Self.palette.count]
        return ZStack {
            Circle().fill(colour.opacity(0.22))
            Image("foodicon-\(item.categoryKey ?? FoodCategoryIcon.fallback)")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: diameter * 0.55, height: diameter * 0.55)
                .foregroundStyle(Color.primary)
        }
        .frame(width: diameter, height: diameter)
        .overlay(Circle().strokeBorder(ringColour, lineWidth: 2))
    }

    private var overflowDisc: some View {
        Text("+\(overflowCount, format: .number)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Color.secondary)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 6)
            .frame(minWidth: diameter, minHeight: diameter)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
            .overlay(Capsule().strokeBorder(ringColour, lineWidth: 2))
    }

    private var ringColour: Color {
        Color(.secondarySystemGroupedBackground)
    }
}

#Preview("Thumbnails: empty") {
    FoodThumbnailStack(thumbnails: [], overflowCount: 0)
        .padding()
}

#Preview("Thumbnails: 2 foods") {
    FoodThumbnailStack(
        thumbnails: previewThumbnails(count: 2),
        overflowCount: 0)
        .padding()
}

#Preview("Thumbnails: 3 + overflow") {
    FoodThumbnailStack(
        thumbnails: previewThumbnails(count: 3),
        overflowCount: 5)
        .padding()
}

private func previewThumbnails(count: Int) -> [ThumbnailItem] {
    let names = ["Yogurt greco", "Riso basmati", "Pollo", "Mela", "Pane integrale", "Uova", "Salmone", "Avocado"]
    let categories = ["food-apple", "food-steak", "food-variant", "bread-slice", "beer", "fish", "egg", "fruit-pineapple"]
    let items = (0..<count).map { index in
        MealItemInput(
            identity: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!,
            name: names[index % names.count],
            kcal: 100,
            loggedAt: Date(timeIntervalSince1970: TimeInterval(index) * 60),
            categoryKey: categories[index % categories.count])
    }
    return MealCardSummary.make(slot: .lunch, items: items, locale: Locale(identifier: "it_IT")).thumbnails
}
