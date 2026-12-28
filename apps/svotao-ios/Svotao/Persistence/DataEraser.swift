import SwiftData

@MainActor
enum DataEraser {
    static func eraseAll(in context: ModelContext) throws {
        do {
            for model in deletionOrder {
                try deleteAll(model, in: context)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func deleteAll<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws {
        for object in try context.fetch(FetchDescriptor<Model>()) {
            context.delete(object)
        }
    }

    private static var deletionOrder: [any PersistentModel.Type] {
        let dependants: [any PersistentModel.Type] = [DiaryEntry.self, RecipeIngredient.self, Recipe.self, Food.self]
        let dependantIDs = Set(dependants.map { ObjectIdentifier($0) })
        return dependants + SvotaoSchema.models.filter { !dependantIDs.contains(ObjectIdentifier($0)) }
    }
}
