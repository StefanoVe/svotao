import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

private func recordCount<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws -> Int {
    try context.fetchCount(FetchDescriptor<Model>())
}

@MainActor
struct DataEraserTests {
    @Test func eraseAllRemovesEveryRecord() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("svotao.store")
        let container = try ModelContainer(
            for: Schema(SvotaoSchema.models), configurations: ModelConfiguration(url: storeURL))
        let context = ModelContext(container)
        let nutrients = Nutrients(kcal: 100, fat: 1, carbs: 10, protein: 5)

        let food = Food(name: "Riso", nutrients: nutrients, source: .manual)
        let recipe = Recipe(name: "Insalata", servings: 2)
        context.insert(Profile(
            sex: "male", birthDate: .now, heightCm: 180, activityLevel: "moderate", goal: "maintain",
            weeklyRateKg: 0.5))
        context.insert(TargetSet(
            effectiveFrom: .now, kcal: 2000, proteinG: 120, carbsG: 200, fatG: 70, source: .manual))
        context.insert(food)
        context.insert(recipe)
        let ingredient = RecipeIngredient(food: food, grams: 100)
        ingredient.recipe = recipe
        context.insert(ingredient)
        context.insert(DiaryEntry(
            day: .now, mealSlot: .lunch, food: food, quantity: 100, unit: .g,
            nutrientsSnapshot: nutrients, origin: .manual))
        try context.save()

        try DataEraser.eraseAll(in: context)

        let freshContext = ModelContext(container)
        for model in SvotaoSchema.models {
            #expect(try recordCount(model, in: freshContext) == 0)
        }
    }
}
