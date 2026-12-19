import AppIntents
import Foundation
import SwiftData

struct FoodEntity: AppEntity, Identifiable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Alimento" }
    static var defaultQuery: FoodEntityQuery { FoodEntityQuery() }

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct FoodEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [FoodEntity] {
        try await FoodLibrary.entities(ids: identifiers)
    }

    func entities(matching string: String) async throws -> [FoodEntity] {
        try await FoodLibrary.search(string)
    }

    func suggestedEntities() async throws -> [FoodEntity] {
        try await FoodLibrary.suggested()
    }
}

@MainActor
enum FoodLibrary {
    static let recentDays = 30
    static let suggestionLimit = 10

    static func entities(ids: [UUID]) throws -> [FoodEntity] {
        try withActiveFoods { foods in
            foods.filter { ids.contains($0.id) }.map(entity)
        }
    }

    static func search(_ text: String) throws -> [FoodEntity] {
        let query = text.trimmingCharacters(in: .whitespaces)
        return try withActiveFoods { foods in
            foods
                .filter {
                    query.isEmpty
                        || $0.name.localizedStandardContains(query)
                        || ($0.brand?.localizedStandardContains(query) ?? false)
                }
                .sorted { lhs, rhs in
                    if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
                .prefix(suggestionLimit)
                .map(entity)
        }
    }

    static func suggested(now: Date = .now) throws -> [FoodEntity] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -recentDays, to: now) ?? now
        return try withActiveFoods { foods in
            func lastUsed(_ food: Food) -> Date { food.entries.map(\.loggedAt).max() ?? .distantPast }
            let favourites = foods.filter(\.isFavorite)
            let recents = foods
                .filter { !$0.isFavorite && lastUsed($0) >= cutoff }
                .sorted { lastUsed($0) > lastUsed($1) }
            return (favourites + recents).prefix(suggestionLimit).map(entity)
        }
    }

    static func food(id: UUID, in context: ModelContext) throws -> Food? {
        var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private static func withActiveFoods<T>(_ body: ([Food]) throws -> T) throws -> T {
        let container = try IntentStore.openContainer()
        let foods = try container.mainContext.fetch(
            FetchDescriptor<Food>(predicate: #Predicate { !$0.isArchived }))
        return try withExtendedLifetime(container) { try body(foods) }
    }

    private static func entity(_ food: Food) -> FoodEntity {
        FoodEntity(id: food.id, name: food.name)
    }
}
