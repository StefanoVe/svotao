import Foundation
import NutritionCore
import SwiftData

// SwiftData models. Each field follows its definition in
// specs/001-svotao-ios-tracker/data-model.md (cited per type below).
// Enum-typed fields are stored as raw strings and exposed through typed accessors,
// so the store does not depend on how Swift encodes enums.

/// data-model.md `Profile` (singleton). Current weight is the latest `WeightLog.kg`.
@Model
final class Profile {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var sexRaw: String            // Profile.sex: female | male
    var birthDate: Date           // Profile.birthDate: age 14–100
    var heightCm: Double          // Profile.heightCm: 120–230
    var activityLevelRaw: String  // Profile.activityLevel
    var goalRaw: String           // Profile.goal
    var weeklyRateKg: Double      // Profile.weeklyRateKg: 0 when maintain, 0.1–1.0 otherwise
    var useActiveEnergy: Bool     // Profile.useActiveEnergy: default false (FR-033)
    var healthKitEnabled: Bool    // Profile.healthKitEnabled: default false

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

/// data-model.md `TargetSet`. The current one is the latest with `effectiveFrom <= today`.
@Model
final class TargetSet {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    @Attribute(.unique) var effectiveFrom: Date  // TargetSet.effectiveFrom (start of day), unique
    var kcal: Int                    // TargetSet.kcal: ≥ 1200 unless belowFloorConfirmed
    var proteinG: Int                // TargetSet.proteinG ≥ 0
    var carbsG: Int                  // TargetSet.carbsG ≥ 0
    var fatG: Int                    // TargetSet.fatG ≥ 0
    var waterMl: Int                 // TargetSet.waterMl: default 2000
    var sourceRaw: String            // TargetSet.source: computed | manual | adaptiveProposal
    var belowFloorConfirmed: Bool    // TargetSet.belowFloorConfirmed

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

/// data-model.md `Food.source`.
enum FoodSource: String, Codable, CaseIterable {
    case openFoodFacts, labelScan, manual, aiEstimate, yazioImport, backupImport
    /// Picked from the YAZIO catalogue (spec 002 FR-012). Not the same as `yazioImport`.
    case yazio
}

/// data-model.md `Food`. Nutrition is per 100 g/ml (`basis`).
@Model
final class Food {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String                 // Food.name: non-empty
    var brand: String?               // Food.brand
    @Attribute(.unique) var barcode: String?  // Food.barcode: 8–14 digits, unique among foods
    var basisRaw: String             // Food.basis
    var nutrients: Nutrients         // Food.nutrients (per basis)
    var servings: [Serving]          // Food.servings: grams > 0
    var sourceRaw: String            // Food.source
    var offLastFetched: Date?        // Food.offLastFetched: set when source == openFoodFacts
    var secondarySourceRaw: String?  // Food.secondarySourceRaw: set after a merged lookup (spec 002 FR-012d)
    var sourceProductId: String? = nil  // Food.sourceProductId: YAZIO product_id or OFF barcode
    var sourceFetchedAt: Date? = nil    // Food.sourceFetchedAt: when values were last taken from the source
    var lastUsedAt: Date? = nil         // Food.lastUsedAt: set on every log or copy; library search sorts by it
    var categoryKey: String? = nil      // Food.categoryKey: icon name from FoodCategoryIcon (YAZIO category or OFF groups)
    var isFavorite: Bool             // Food.isFavorite
    var isArchived: Bool             // Food.isArchived
    var consistencyWarning: Bool     // Food.nutrients validation result (FR-008)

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

/// data-model.md `Recipe.ingredients` element.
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

/// data-model.md `Recipe`. Per-serving nutrition is derived, never stored.
@Model
final class Recipe {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String                 // Recipe.name: non-empty
    @Relationship(deleteRule: .cascade, inverse: \RecipeIngredient.recipe)
    var ingredients: [RecipeIngredient] = []  // Recipe.ingredients: at least 1
    var servings: Int                // Recipe.servings ≥ 1
    var cookedWeightG: Double?       // Recipe.cookedWeightG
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

/// data-model.md `DiaryEntry.origin`.
enum EntryOrigin: String, Codable, CaseIterable {
    case manual, search, barcode, labelScan, suggestion, copy, recurring, freeText, intent, `import`
}

/// data-model.md `DiaryEntry`.
@Model
final class DiaryEntry {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date                    // DiaryEntry.day: local calendar day (start of day), chosen by the user
    var loggedAt: Date               // DiaryEntry.loggedAt
    var mealSlotRaw: String          // DiaryEntry.mealSlot
    var food: Food?                  // DiaryEntry.food: exactly one of food / recipe
    var recipe: Recipe?              // DiaryEntry.recipe
    var quantity: Double             // DiaryEntry.quantity > 0
    var unitRaw: String              // DiaryEntry.unit: g | ml | serving
    var servingLabel: String?        // with unit == serving: the Serving.label
    var nutrientsSnapshot: Nutrients // DiaryEntry.nutrientsSnapshot: absolute values for this entry
    var originRaw: String            // DiaryEntry.origin
    var isEstimate: Bool             // DiaryEntry.isEstimate
    var healthKitSyncVersion: Int    // DiaryEntry.healthKitSyncVersion: +1 on each edit

    init(
        day: Date, mealSlot: MealSlot, food: Food? = nil, recipe: Recipe? = nil, quantity: Double,
        unit: QuantityUnit, servingLabel: String? = nil, nutrientsSnapshot: Nutrients,
        origin: EntryOrigin, isEstimate: Bool = false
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
        self.isEstimate = isEstimate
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

/// data-model.md `WaterLog`.
@Model
final class WaterLog {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date
    var loggedAt: Date
    var ml: Int                      // WaterLog.ml > 0
    var originRaw: String            // WaterLog.origin (same values as DiaryEntry.origin)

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

/// data-model.md `WeightLog`. One Svotao weight per day.
@Model
final class WeightLog {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var day: Date
    var measuredAt: Date
    var kg: Double                   // WeightLog.kg: 25–350
    var sourceRaw: String            // WeightLog.source: svotao | healthKit
    var healthKitUUID: UUID?         // WeightLog.healthKitUUID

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

/// One item of a recurring meal (data-model.md `RecurringMeal.items`).
struct RecurringItem: Codable, Hashable {
    var foodId: UUID?
    var recipeId: UUID?
    var quantity: Double
    var unit: QuantityUnit
    var servingLabel: String?
}

/// data-model.md `RecurringMeal`.
@Model
final class RecurringMeal {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var name: String
    var mealSlotRaw: String
    var weekdays: Int                // RecurringMeal.weekdays: bitmask, bit 0 = Monday … bit 6 = Sunday
    var items: [RecurringItem]       // RecurringMeal.items
    var isActive: Bool               // RecurringMeal.isActive
    var lastConfirmedDay: Date?      // RecurringMeal.lastConfirmedDay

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

/// data-model.md `HabitPattern` (derived cache; can be deleted and rebuilt, never exported).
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

/// data-model.md `ReminderSettings` (singleton).
@Model
final class ReminderSettings {
    var mealRemindersEnabled: Bool = false
    var waterRemindersEnabled: Bool = false
    var weighInWeekday: Int?         // 1 = Monday … 7 = Sunday; nil = off
    var weighInMinute: Int?
    var quietStartMinute: Int = 22 * 60
    var quietEndMinute: Int = 7 * 60
    init() {}
}

/// data-model.md `AssistantSettings` (singleton). Availability is read at runtime, not stored.
@Model
final class AssistantSettings {
    var freeTextEnabled: Bool = true
    var diaryQuestionsEnabled: Bool = true
    init() {}
}

/// data-model.md `ImportRecord`.
@Model
final class ImportRecord {
    @Attribute(.unique) var id: UUID
    var kindRaw: String              // ImportRecord.kind: svotaoBackup | yazioGDPR
    var fileName: String
    var importedAt: Date
    var counts: [String: Int]        // ImportRecord.counts
    var skippedSummary: [String]     // ImportRecord.skipped, as "entity: reason (excerpt)"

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
        HabitPatternRecord.self, ReminderSettings.self, AssistantSettings.self, ImportRecord.self,
    ]
}
