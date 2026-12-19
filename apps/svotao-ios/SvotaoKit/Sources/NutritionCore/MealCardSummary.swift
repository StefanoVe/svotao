import Foundation

public struct MealItemInput: Sendable, Equatable {
    public var identity: UUID
    public var name: String
    public var kcal: Double
    public var loggedAt: Date
    public var categoryKey: String?

    public init(identity: UUID, name: String, kcal: Double, loggedAt: Date, categoryKey: String? = nil) {
        self.identity = identity
        self.name = name
        self.kcal = kcal
        self.loggedAt = loggedAt
        self.categoryKey = categoryKey
    }
}

public struct ThumbnailItem: Sendable, Equatable {
    public let identity: UUID
    public let monogram: Monogram
    public let categoryKey: String?
}

public struct MealCardSummary: Sendable, Equatable {
    public static let thumbnailLimit = 3

    public let slot: MealSlot
    public let kcal: Int
    public let entryCount: Int
    public let distinctFoodCount: Int
    public let thumbnails: [ThumbnailItem]
    public let overflowCount: Int

    public static func make(
        slot: MealSlot,
        items: [MealItemInput],
        paletteCount: Int = Monogram.defaultPaletteCount,
        locale: Locale = .current
    ) -> MealCardSummary {
        let kcalSum = items.reduce(0.0) { $0 + $1.kcal }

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
