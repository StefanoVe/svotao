import Foundation
import MealAssistant
import NutritionCore
import SwiftData

enum EstimateFoodSaverError: Error, Equatable {
    case invalidEstimate
}

struct EstimateUpsertResult {
    let food: Food
    let undo: EstimateUndo
}

@MainActor
struct EstimateFoodSaver {
    static let servingLabel = "porzione stimata"

    let context: ModelContext

    func upsert(name: String, basis: Basis, per100: Nutrients, portionGrams: Double) throws -> EstimateUpsertResult {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValid(name: trimmedName, basis: basis, per100: per100, portionGrams: portionGrams)
        else { throw EstimateFoodSaverError.invalidEstimate }

        if let existing = try estimateFood(named: trimmedName) {
            let previous = EstimateSnapshot(
                name: existing.name, basis: existing.basis, per100: existing.nutrients,
                portionGrams: existing.servings.first?.grams ?? 0)
            write(basis: basis, per100: per100, portionGrams: portionGrams, to: existing)
            try context.save()
            return EstimateUpsertResult(food: existing, undo: .replaced(foodID: existing.id, previous: previous))
        }

        let food = Food(
            name: trimmedName, basis: basis, nutrients: per100,
            servings: Self.servings(for: portionGrams), source: .aiEstimate,
            consistencyWarning: NutrientValidation.validate(per100, basis: basis).consistencyWarning)
        context.insert(food)
        try context.save()
        return EstimateUpsertResult(food: food, undo: .created(foodID: food.id))
    }

    func undo(_ undo: EstimateUndo) throws {
        switch undo {
        case let .created(foodID):
            try deleteCreatedFood(id: foodID)
        case let .replaced(foodID, previous):
            try restore(foodID: foodID, previous: previous)
        }
    }

    private func write(basis: Basis, per100: Nutrients, portionGrams: Double, to food: Food) {
        food.basis = basis
        food.nutrients = per100
        food.servings = Self.servings(for: portionGrams)
        food.consistencyWarning = NutrientValidation.validate(per100, basis: basis).consistencyWarning
        food.updatedAt = .now
    }

    private func restore(foodID: UUID, previous: EstimateSnapshot) throws {
        guard let food = try food(id: foodID) else { return }
        write(basis: previous.basis, per100: previous.per100, portionGrams: previous.portionGrams, to: food)
        try context.save()
    }

    private func deleteCreatedFood(id: UUID) throws {
        guard let food = try food(id: id), food.entries.isEmpty else { return }
        context.delete(food)
        try context.save()
    }

    private func food(id: UUID) throws -> Food? {
        try context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.id == id })).first
    }

    private func estimateFood(named name: String) throws -> Food? {
        let estimateRaw = FoodSource.aiEstimate.rawValue
        let estimates = try context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.sourceRaw == estimateRaw }))
        let key = EstimateNaming.key(name)
        return estimates.first { EstimateNaming.key($0.name) == key }
    }

    private static func servings(for portionGrams: Double) -> [Serving] {
        [Serving(label: servingLabel, grams: portionGrams)]
    }

    private static func isValid(name: String, basis: Basis, per100: Nutrients, portionGrams: Double) -> Bool {
        (1...80).contains(name.count)
            && (1...2000).contains(portionGrams)
            && hasPlausibleValues(per100)
            && NutrientValidation.validate(per100, basis: basis).isValid
    }

    private static func hasPlausibleValues(_ n: Nutrients) -> Bool {
        let macros = [n.fat, n.carbs, n.protein]
        let optionals = [n.saturatedFat, n.sugars, n.fiber, n.salt].compactMap { $0 }
        return (0...900).contains(n.kcal)
            && macros.allSatisfy { (0...100).contains($0) }
            && macros.reduce(0, +) <= 105
            && optionals.allSatisfy { (0...100).contains($0) }
    }
}
