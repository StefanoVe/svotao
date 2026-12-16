import Foundation
import NutritionCore
import SwiftData

/// One proposed diary line, editable before anything is saved (FR-021).
struct MealProposal: Identifiable {
    let id = UUID()
    /// The name as the model extracted it. Shown when no library food matches.
    var name: String
    /// The item as parsed, kept so an unmatched proposal can be matched again later.
    var parsed: MealDraftItem
    var food: Food?
    var quantity: Double
    var unit: QuantityUnit
    var servingLabel: String?
    var slot: MealSlot
    /// True when the quantity was not stated and a default was used (serving or 100 g).
    var isEstimate: Bool
}

/// Matches parsed items against the personal library and builds the proposals (research R6).
/// Nutrition is never taken from the model: it comes from the matched `Food`.
@MainActor
struct MealDraftResolver {
    let context: ModelContext

    /// Resolves every item of `draft`. Items with no name are dropped.
    func resolve(_ draft: MealDraft, defaultSlot: MealSlot) throws -> [MealProposal] {
        try draft.items.compactMap { item in
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return try proposal(for: item, name: name, defaultSlot: defaultSlot)
        }
    }

    /// Matches an unmatched proposal again, e.g. after the user searched or created the food.
    /// Proposals that already have a food are returned unchanged.
    func rematch(_ proposal: MealProposal, defaultSlot: MealSlot) throws -> MealProposal {
        guard proposal.food == nil else { return proposal }
        return try self.proposal(for: proposal.parsed, name: proposal.name, defaultSlot: proposal.slot)
    }

    /// Logs every matched proposal with origin `.freeText`, all or nothing: every row is checked
    /// first, so a bad quantity cannot leave some rows saved and others not. Returns the count logged.
    /// Unmatched proposals are skipped and stay in the list.
    @discardableResult
    func logAll(_ proposals: [MealProposal], day: Date) throws -> Int {
        let matched = proposals.filter { $0.food != nil }
        for p in matched {
            guard let food = p.food, p.quantity > 0,
                  DiaryRepository.snapshot(
                    food: food, recipe: nil, quantity: p.quantity, unit: p.unit,
                    servingLabel: p.servingLabel) != nil
            else { throw RepositoryError.invalidQuantity }
        }
        let repo = DiaryRepository(context: context)
        for p in matched {
            guard let food = p.food else { continue }
            try repo.log(
                food: food, quantity: p.quantity, unit: p.unit, servingLabel: p.servingLabel,
                slot: p.slot, day: day, origin: .freeText, isEstimate: p.isEstimate)
        }
        return matched.count
    }

    // MARK: - Matching

    private func proposal(for item: MealDraftItem, name: String, defaultSlot: MealSlot) throws -> MealProposal {
        let slot = Self.slot(from: item.slot) ?? defaultSlot
        let stated = Self.statedAmount(item)
        guard let food = try bestMatch(for: name) else {
            // No library match yet: keep the stated amount so a later match can use it.
            return MealProposal(
                name: name, parsed: item, food: nil, quantity: stated?.amount ?? 100,
                unit: stated?.unit ?? .g, servingLabel: nil, slot: slot, isEstimate: stated == nil)
        }
        let basisUnit: QuantityUnit = food.basis == .per100ml ? .ml : .g

        // Grams or millilitres stated: use them as written.
        if let stated {
            return MealProposal(
                name: name, parsed: item, food: food, quantity: stated.amount,
                unit: basisUnit, servingLabel: nil,
                slot: slot, isEstimate: false)
        }
        // Portion, piece or no unit: one serving of the food (or 100 g), marked as an estimate.
        let count = item.quantity.flatMap { $0 > 0 ? $0 : nil } ?? 1
        if let first = food.servings.first {
            return MealProposal(
                name: name, parsed: item, food: food, quantity: count, unit: .serving,
                servingLabel: first.label, slot: slot, isEstimate: true)
        }
        return MealProposal(
            name: name, parsed: item, food: food, quantity: 100, unit: basisUnit,
            servingLabel: nil, slot: slot, isEstimate: true)
    }

    /// Best library match: exact name, then name prefix, then substring. Ties keep the
    /// library order (favourites, then recents).
    private func bestMatch(for name: String) throws -> Food? {
        let repo = FoodRepository(context: context)
        var candidates = try repo.search(name, limit: 30)
        if candidates.isEmpty {
            // Multi-word phrases may fail as a whole; retry with the longest word.
            let longest = name.split(separator: " ").map(String.init).max { $0.count < $1.count } ?? name
            if longest != name { candidates = try repo.search(longest, limit: 30) }
        }
        let q = Self.normalize(name)
        let scored = candidates.enumerated().map { index, food -> (Int, Int, Food) in
            let n = Self.normalize(food.name)
            let score = n == q ? 3 : (n.hasPrefix(q) ? 2 : 1)
            return (score, index, food)
        }
        return scored.sorted { ($0.0, -$0.1) > ($1.0, -$1.1) }.first?.2
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive],
                     locale: Locale(identifier: "it_IT"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Amount in grams or millilitres when the item states one (g, gr, ml, l, cl). Nil otherwise.
    static func statedAmount(_ item: MealDraftItem) -> (amount: Double, unit: QuantityUnit)? {
        guard let q = item.quantity, q > 0, let unit = item.unit.map(normalize) else { return nil }
        switch unit {
        case "g", "gr", "grammi", "grammo": return (q, .g)
        case "ml", "millilitri": return (q, .ml)
        case "cl": return (q * 10, .ml)
        case "l", "litro", "litri": return (q * 1000, .ml)
        default: return nil
        }
    }

    static func slot(from text: String?) -> MealSlot? {
        guard let text else { return nil }
        let t = normalize(text)
        if t.contains("colazion") { return .breakfast }
        if t.contains("pranz") { return .lunch }
        if t.contains("cen") { return .dinner }
        if t.contains("spuntin") { return .snack }
        return nil
    }
}
