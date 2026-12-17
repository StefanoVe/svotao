import NutritionCore
import SwiftUI

/// The overlapping food discs of a meal card (T038; research R9; FR-014, FR-016, FR-017).
///
/// There are no pictures: every disc shows the food's category icon (`FoodCategoryIcon`, or the
/// fallback icon when the food has no category) on a palette colour at 22% opacity. The palette is the
/// six system colours below. It never uses the nutrient ring hues, yellow (`Warning`), red (destructive)
/// or blue (accent). Colour is decoration only; the icon is `.primary`.
///
/// The stack is hidden from VoiceOver, because the card header already says how many foods there are.
/// It makes no network request and draws nothing when `thumbnails` is empty.
struct FoodThumbnailStack: View {
    /// The app-owned palette. `Monogram.paletteIndex` is always in `0..<Monogram.defaultPaletteCount`.
    private static var palette: [Color] {
        [.pink, .brown, .cyan, .mint, .indigo, .gray]
    }

    let thumbnails: [ThumbnailItem]
    /// The "+N" disc is shown iff this is above 0.
    let overflowCount: Int

    /// Disc diameter; grows with Dynamic Type up to 44 pt (H5), so the stack keeps its place in the header.
    @ScaledMetric(relativeTo: .footnote) private var scaledDiameter: CGFloat = 28
    private var diameter: CGFloat { min(scaledDiameter, 44) }

    /// About 30% of each disc overlaps the one before it.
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
            // N2: the letters stay inside the 44 pt discs, so the text is capped at `.accessibility1`.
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

    /// "+N" in a capsule that grows with its text, so three digits fit (L3). The text is capped at
    /// `.accessibility1`, because the disc is decorative and hidden from VoiceOver.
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

    /// The 2 pt ring that separates overlapping discs, in the card background.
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

/// Preview-only sample thumbnails, built through `MealCardSummary.make` (`ThumbnailItem` has no public
/// initialiser). Stable identities, so the palette colours do not change between runs.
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
