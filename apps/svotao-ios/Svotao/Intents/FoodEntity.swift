import AppIntents
import Foundation
import SwiftData

/// A library food as seen by Shortcuts, Siri and widgets (contracts/app-intents.md, Entities).
struct FoodEntity: AppEntity, Identifiable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Alimento" }
    static var defaultQuery: FoodEntityQuery { FoodEntityQuery() }

    /// Food UUID (data-model.md `Food.id`).
    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

/// Library-only query: favourites, recent foods (last 30 days) and name search. Never online.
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

/// Food lookups against the shared store. Each call opens its own container.
@MainActor
enum FoodLibrary {
    static let recentDays = 30
    static let suggestionLimit = 10

    static func entities(ids: [UUID]) throws -> [FoodEntity] {
        let foods = try active()
        return foods.filter { ids.contains($0.id) }.map(entity)
    }

    /// Name and brand search, favourites first (FR-013 "library only").
    static func search(_ text: String) throws -> [FoodEntity] {
        let query = text.trimmingCharacters(in: .whitespaces)
        let matches = try active().filter {
            query.isEmpty
                || $0.name.localizedStandardContains(query)
                || ($0.brand?.localizedStandardContains(query) ?? false)
        }
        return matches.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        .prefix(suggestionLimit)
        .map(entity)
    }

    /// Favourites, then foods logged in the last 30 days, most recent first.
    static func suggested(now: Date = .now) throws -> [FoodEntity] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -recentDays, to: now) ?? now
        let foods = try active()
        func lastUsed(_ food: Food) -> Date { food.entries.map(\.loggedAt).max() ?? .distantPast }
        let favourites = foods.filter(\.isFavorite)
        let recents = foods
            .filter { !$0.isFavorite && lastUsed($0) >= cutoff }
            .sorted { lastUsed($0) > lastUsed($1) }
        return (favourites + recents).prefix(suggestionLimit).map(entity)
    }

    static func food(id: UUID, in context: ModelContext) throws -> Food? {
        var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private static func active() throws -> [Food] {
        let container = try IntentStore.openContainer()
        return try container.mainContext.fetch(FetchDescriptor<Food>(predicate: #Predicate { !$0.isArchived }))
    }

    private static func entity(_ food: Food) -> FoodEntity {
        FoodEntity(id: food.id, name: food.name)
    }
}
