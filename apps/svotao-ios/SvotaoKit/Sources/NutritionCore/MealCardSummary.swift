import Foundation

/// One diary entry as the meal card needs it (data-model.md `MealCardSummary`, `MealItemInput`).
/// The app builds it from `DiaryEntry`; `identity` is `food?.id ?? recipe?.id ?? entry.id`.
public struct MealItemInput: Sendable, Equatable {
    public var identity: UUID
    public var name: String
    public var kcal: Double
    public var loggedAt: Date
    /// `FoodCategoryIcon` name of the food (`Food.categoryKey`); nil when the food has no category.
    public var categoryKey: String?

    public init(identity: UUID, name: String, kcal: Double, loggedAt: Date, categoryKey: String? = nil) {
        self.identity = identity
        self.name = name
        self.kcal = kcal
        self.loggedAt = loggedAt
        self.categoryKey = categoryKey
    }
}

/// One thumbnail of the meal stack (data-model.md `ThumbnailItem`).
public struct ThumbnailItem: Sendable, Equatable {
    public let identity: UUID
    public let monogram: Monogram
    /// `FoodCategoryIcon` name shown on the disc; nil when the food has no category.
    public let categoryKey: String?
}

/// What one meal card renders for one slot on one day (data-model.md `MealCardSummary`).
public struct MealCardSummary: Sendable, Equatable {
    /// The stack shows at most this many distinct items.
    public static let thumbnailLimit = 3

    public let slot: MealSlot
    /// Rounded once, after summing every entry of the slot.
    public let kcal: Int
    /// All entries, including duplicates of the same food.
    public let entryCount: Int
    public let distinctFoodCount: Int
    /// The first distinct items in `loggedAt` order, at most `thumbnailLimit`.
    public let thumbnails: [ThumbnailItem]
    /// `max(distinctFoodCount − thumbnailLimit, 0)`. The "+N" disc shows when this is above 0.
    public let overflowCount: Int

    /// `paletteCount` and `locale` are passed through to `Monogram`. The app owns the palette.
    public static func make(
        slot: MealSlot,
        items: [MealItemInput],
        paletteCount: Int = Monogram.defaultPaletteCount,
        locale: Locale = .current
    ) -> MealCardSummary {
        let kcalSum = items.reduce(0.0) { $0 + $1.kcal }

        // Stable order by loggedAt; ties keep the input order.
        let ordered = items.enumerated()
            .sorted { lhs, rhs in
                lhs.element.loggedAt != rhs.element.loggedAt
                    ? lhs.element.loggedAt < rhs.element.loggedAt
                    : lhs.offset < rhs.offset
            }
            .map(\.element)

        var seen = Set<UUID>()
        var distinct: [MealItemInput] = []
        for item in ordered where seen.insert(item.identity).inserted {
            distinct.append(item)
        }

        let thumbnails = distinct.prefix(thumbnailLimit).map { item in
            ThumbnailItem(
                identity: item.identity,
                monogram: Monogram.make(
                    name: item.name, identity: item.identity,
                    paletteCount: paletteCount, locale: locale),
                categoryKey: item.categoryKey)
        }

        return MealCardSummary(
            slot: slot,
            kcal: Int(kcalSum.rounded()),
            entryCount: items.count,
            distinctFoodCount: distinct.count,
            thumbnails: thumbnails,
            overflowCount: max(distinct.count - thumbnailLimit, 0))
    }
}
