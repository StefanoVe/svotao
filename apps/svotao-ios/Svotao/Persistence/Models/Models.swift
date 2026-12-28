import Foundation
import NutritionCore
import SwiftData

@Model
final class Profile {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var sexRaw: String
    var birthDate: Date
    var heightCm: Double
    var activityLevelRaw: String
    var goalRaw: String
    var weeklyRateKg: Double
    var useActiveEnergy: Bool
    var healthKitEnabled: Bool

    init(
        sex: String, birthDate: Date, heightCm: Double, activityLevel: String, goal: String,
        weeklyRateKg: Double
    ) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        sexRaw = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        activityLevelRaw = activityLevel
        goalRaw = goal
        self.weeklyRateKg = weeklyRateKg
        useActiveEnergy = false
        healthKitEnabled = false
    }

    static let heightRange = 120.0...230.0
    static let ageRange = 14...100
    static let weeklyRateRange = 0.1...1.0
}

@Model
final class TargetSet {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    @Attribute(.unique) var effectiveFrom: Date
    var kcal: Int
    var proteinG: Int
    var carbsG: Int
    var fatG: Int
    var waterMl: Int
    var sourceRaw: String
    var belowFloorConfirmed: Bool

    init(
        effectiveFrom: Date, kcal: Int, proteinG: Int, carbsG: Int, fatG: Int,
        waterMl: Int = 2000, source: TargetSource, belowFloorConfirmed: Bool = false
    ) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.effectiveFrom = effectiveFrom
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.waterMl = waterMl
        sourceRaw = source.rawValue
        self.belowFloorConfirmed = belowFloorConfirmed
    }

    var source: TargetSource { TargetSource(rawValue: sourceRaw) ?? .computed }
    static let kcalFloor = 1200
}

enum TargetSource: String, Codable, CaseIterable { case computed, manual, adaptiveProposal }

enum FoodSource: String, Codable, CaseIterable {
    case openFoodFacts, labelScan, manual, aiEstimate, yazioImport, backupImport
    case yazio
}

@Model
final class Food {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String
    var brand: String?
    @Attribute(.unique) var barcode: String?
    var basisRaw: String
    var nutrients: Nutrients
    var servings: [Serving]
    var sourceRaw: String
    var offLastFetched: Date?
    var secondarySourceRaw: String?
    var sourceProductId: String? = nil
    var sourceFetchedAt: Date? = nil
    var lastUsedAt: Date? = nil
    var categoryKey: String? = nil
    var isFavorite: Bool
    var isArchived: Bool
    var consistencyWarning: Bool

    @Relationship(deleteRule: .deny, inverse: \DiaryEntry.food) var entries: [DiaryEntry] = []

    init(
        name: String, brand: String? = nil, barcode: String? = nil, basis: Basis = .per100g,
        nutrients: Nutrients, servings: [Serving] = [], source: FoodSource,
        consistencyWarning: Bool = false
    ) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.name = name
        self.brand = brand
        self.barcode = barcode
        basisRaw = basis.rawValue
        self.nutrients = nutrients
        self.servings = servings
        sourceRaw = source.rawValue
        offLastFetched = nil
        isFavorite = false
        isArchived = false
        self.consistencyWarning = consistencyWarning
    }

    var basis: Basis {
        get { Basis(rawValue: basisRaw) ?? .per100g }
        set { basisRaw = newValue.rawValue }
    }
    var source: FoodSource { FoodSource(rawValue: sourceRaw) ?? .manual }
    var secondarySource: FoodSource? { secondarySourceRaw.flatMap { FoodSource(rawValue: $0) } }
}

@Model
final class RecipeIngredient {
    @Attribute(.unique) var id: UUID
    var food: Food?
    var grams: Double
    var recipe: Recipe?

    init(food: Food, grams: Double) {
        id = UUID()
        self.food = food
        self.grams = grams
    }
}

@Model
final class Recipe {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \RecipeIngredient.recipe)
    var ingredients: [RecipeIngredient] = []
    var servings: Int
    var cookedWeightG: Double?
    @Relationship(deleteRule: .deny, inverse: \DiaryEntry.recipe) var entries: [DiaryEntry] = []

    init(name: String, servings: Int, cookedWeightG: Double? = nil) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.name = name
        self.servings = servings
        self.cookedWeightG = cookedWeightG
    }
}

enum EntryOrigin: String, Codable, CaseIterable {
    case manual, search, barcode, labelScan, suggestion, copy, recurring, freeText, intent, `import`, assistant
}

@Model
final class DiaryEntry {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date
    var loggedAt: Date
    var mealSlotRaw: String
    var food: Food?
    var recipe: Recipe?
    var quantity: Double
    var unitRaw: String
    var servingLabel: String?
    var nutrientsSnapshot: Nutrients
    var originRaw: String
    var nutritionEstimated: Bool = false
    var healthKitSyncVersion: Int

    init(
        day: Date, mealSlot: MealSlot, food: Food? = nil, recipe: Recipe? = nil, quantity: Double,
        unit: QuantityUnit, servingLabel: String? = nil, nutrientsSnapshot: Nutrients,
        origin: EntryOrigin
    ) {
        precondition((food == nil) != (recipe == nil), "DiaryEntry needs exactly one of food or recipe")
        precondition(quantity > 0, "DiaryEntry.quantity must be > 0")
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.day = day
        loggedAt = .now
        mealSlotRaw = mealSlot.rawValue
        self.food = food
        self.recipe = recipe
        self.quantity = quantity
        unitRaw = unit.rawValue
        self.servingLabel = servingLabel
        self.nutrientsSnapshot = nutrientsSnapshot
        originRaw = origin.rawValue
        healthKitSyncVersion = 1
    }

    var mealSlot: MealSlot {
        get { MealSlot(rawValue: mealSlotRaw) ?? .snack }
        set { mealSlotRaw = newValue.rawValue }
    }
    var unit: QuantityUnit {
        get { QuantityUnit(rawValue: unitRaw) ?? .g }
        set { unitRaw = newValue.rawValue }
    }
    var origin: EntryOrigin { EntryOrigin(rawValue: originRaw) ?? .manual }
    var displayName: String { food?.name ?? recipe?.name ?? "" }
}

@Model
final class WaterLog {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date
    var loggedAt: Date
    var ml: Int
    var originRaw: String

    init(day: Date, ml: Int, origin: EntryOrigin) {
        precondition(ml > 0, "WaterLog.ml must be > 0")
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.day = day
        loggedAt = .now
        self.ml = ml
        originRaw = origin.rawValue
    }
}

enum WeightSource: String, Codable { case svotao, healthKit }

@Model
final class WeightLog {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date
    var measuredAt: Date
    var kg: Double
    var sourceRaw: String
    var healthKitUUID: UUID?

    init(day: Date, measuredAt: Date = .now, kg: Double, source: WeightSource, healthKitUUID: UUID? = nil) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.day = day
        self.measuredAt = measuredAt
        self.kg = kg
        sourceRaw = source.rawValue
        self.healthKitUUID = healthKitUUID
    }

    var source: WeightSource { WeightSource(rawValue: sourceRaw) ?? .svotao }
    static let kgRange = 25.0...350.0
}

struct RecurringItem: Codable, Hashable {
    var foodId: UUID?
    var recipeId: UUID?
    var quantity: Double
    var unit: QuantityUnit
    var servingLabel: String?
}

@Model
final class RecurringMeal {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String
    var mealSlotRaw: String
    var weekdays: Int
    var items: [RecurringItem]
    var isActive: Bool
    var lastConfirmedDay: Date?

    init(name: String, mealSlot: MealSlot, weekdays: Int, items: [RecurringItem]) {
        id = UUID()
        createdAt = .now
        updatedAt = .now
        self.name = name
        mealSlotRaw = mealSlot.rawValue
        self.weekdays = weekdays
        self.items = items
        isActive = true
        lastConfirmedDay = nil
    }

    var mealSlot: MealSlot { MealSlot(rawValue: mealSlotRaw) ?? .snack }
}

@Model
final class HabitPatternRecord {
    var key: String
    var mealSlotRaw: String
    var weekdayTypeRaw: String
    var medianMinuteOfDay: Int
    var score: Double
    var lastSeen: Date

    init(key: String, mealSlot: String, weekdayType: String, medianMinuteOfDay: Int, score: Double, lastSeen: Date) {
        self.key = key
        mealSlotRaw = mealSlot
        weekdayTypeRaw = weekdayType
        self.medianMinuteOfDay = medianMinuteOfDay
        self.score = score
        self.lastSeen = lastSeen
    }
}

@Model
final class ReminderSettings {
    var mealRemindersEnabled: Bool = false
    var waterRemindersEnabled: Bool = false
    var weighInWeekday: Int?
    var weighInMinute: Int?
    var quietStartMinute: Int = 22 * 60
    var quietEndMinute: Int = 7 * 60
    init() {}
}

@Model
final class ImportRecord {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var fileName: String
    var importedAt: Date
    var counts: [String: Int]
    var skippedSummary: [String]

    init(kind: String, fileName: String, counts: [String: Int], skippedSummary: [String]) {
        id = UUID()
        kindRaw = kind
        self.fileName = fileName
        importedAt = .now
        self.counts = counts
        self.skippedSummary = skippedSummary
    }
}

enum SvotaoSchema {
    static let models: [any PersistentModel.Type] = [
        Profile.self, TargetSet.self, Food.self, RecipeIngredient.self, Recipe.self,
        DiaryEntry.self, WaterLog.self, WeightLog.self, RecurringMeal.self,
        HabitPatternRecord.self, ReminderSettings.self, ImportRecord.self,
    ]
}

extension TargetSet {
    var targetValues: TargetValues {
        TargetValues(kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG, waterMl: waterMl)
    }
}
