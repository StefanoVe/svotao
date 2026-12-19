import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import SwiftData

enum AssistantLoggerError: Error, Equatable {
    case noChosenCandidate
    case libraryFoodMissing
    case missingPortion
}

struct AssistantLogResult: Equatable {
    var entryIds: [UUID]
    var estimateUndo: [EstimateUndo]
}

@MainActor
struct AssistantLogger {
    let context: ModelContext

    func log(_ rows: [RequestedFood]) throws -> AssistantLogResult {
        try rows.forEach(requireConfirmable)
        var result = AssistantLogResult(entryIds: [], estimateUndo: [])
        do {
            for row in rows {
                guard let grams = row.portion?.grams else { throw AssistantLoggerError.missingPortion }
                let (food, estimateUndo) = try food(for: row)
                if let estimateUndo {
                    result.estimateUndo.append(estimateUndo)
                }
                let entry = try DiaryRepository(context: context).log(
                    food: food, quantity: grams, unit: .g,
                    slot: row.meal, day: row.day, origin: .assistant)
                result.entryIds.append(entry.id)
            }
        } catch {
            try? undo(result)
            throw error
        }
        return result
    }

    func undo(_ result: AssistantLogResult) throws {
        let repository = DiaryRepository(context: context)
        for entry in try entries(withIds: result.entryIds) {
            try repository.delete(entry)
        }
        let saver = EstimateFoodSaver(context: context)
        for estimateUndo in result.estimateUndo.reversed() {
            try saver.undo(estimateUndo)
        }
    }

    private func requireConfirmable(_ row: RequestedFood) throws {
        guard row.portion != nil else { throw AssistantLoggerError.missingPortion }
        if row.state == .estimate {
            guard row.estimate != nil else { throw AssistantLoggerError.noChosenCandidate }
        } else if row.chosen == nil {
            throw AssistantLoggerError.noChosenCandidate
        }
    }

    private func food(for row: RequestedFood) throws -> (Food, EstimateUndo?) {
        if row.state == .estimate, let estimate = row.estimate {
            let saved = try EstimateFoodSaver(context: context).upsert(
                name: estimate.name, basis: estimate.basis, per100: estimate.per100,
                portionGrams: estimate.portionGrams)
            return (saved.food, saved.undo)
        }
        guard let chosen = row.chosen else { throw AssistantLoggerError.noChosenCandidate }
        return (try food(for: chosen), nil)
    }

    private func food(for candidate: Candidate) throws -> Food {
        switch candidate.provider {
        case .library:
            try libraryFood(id: candidate.productId)
        case .openFoodFacts:
            try savedFood(from: candidate, source: .openFoodFacts)
        case .yazio:
            try savedFood(from: candidate, source: .yazio)
        }
    }

    private func libraryFood(id productId: String) throws -> Food {
        guard let id = UUID(uuidString: productId),
              let food = try context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.id == id })).first
        else { throw AssistantLoggerError.libraryFoodMissing }
        return food
    }

    private func savedFood(from candidate: Candidate, source: ProductSource) throws -> Food {
        let product = RemoteProduct(
            barcode: candidate.barcode ?? "", name: candidate.name, brand: candidate.brand,
            quantity: nil, servingSize: nil, servingGrams: nil, basis: candidate.basis,
            nutrients: candidate.nutrients, missingFields: candidate.missingFields, source: source,
            sourceProductId: candidate.productId, servings: candidate.servings,
            categoryKey: candidate.categoryKey)
        return try OnlineFoodSaver(context: context).saveOnline(
            product, eans: [candidate.barcode].compactMap { $0 })
    }

    private func entries(withIds ids: [UUID]) throws -> [DiaryEntry] {
        try context.fetch(FetchDescriptor<DiaryEntry>()).filter { ids.contains($0.id) }
    }
}
