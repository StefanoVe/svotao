import Foundation
import NutritionCore

/// Entity names used in `MergePlan.counts` and `SkippedRecord.entity` (raw values match the JSON keys).
public enum BackupEntity: String, CaseIterable, Sendable {
    case profile
    case targetSets
    case foods
    case recipes
    case diaryEntries
    case waterLogs
    case weightLogs
    case recurringMeals
    case reminderSettings
    case assistantSettings
}

public enum SkipReason: Equatable, Sendable {
    /// The id already exists in the store. The existing record is kept.
    case alreadyPresent
    /// A food with another id but the same barcode exists. References are re-linked to it.
    case barcodeConflict
    /// The record fails validation. The payload names the rule.
    case invalid(String)
    /// The record references a food or recipe that is neither in the backup nor in the store.
    case unknownReference
}

public struct SkippedRecord: Equatable, Sendable {
    public var entity: String
    public var id: UUID?
    public var reason: SkipReason
    /// A short JSON excerpt of the record, for the import report. `nil` when not useful.
    public var rawExcerpt: String?

    public init(entity: String, id: UUID?, reason: SkipReason, rawExcerpt: String? = nil) {
        self.entity = entity
        self.id = id
        self.reason = reason
        self.rawExcerpt = rawExcerpt
    }
}

/// What a merge would write, with everything that is skipped and why. Nothing is written by the planner.
/// The app inserts the records in one transaction (all or nothing).
public struct MergePlan: Equatable, Sendable {
    public var profile: ProfileDTO?
    public var targetSets: [TargetSetDTO]
    public var foods: [FoodDTO]
    /// Ingredients already re-linked through `foodIdRemap`.
    public var recipes: [RecipeDTO]
    /// `foodId` already re-linked through `foodIdRemap`.
    public var diaryEntries: [DiaryEntryDTO]
    public var waterLogs: [WaterLogDTO]
    /// Only `source == "svotao"` weights. HealthKit weights are dropped.
    public var weightLogs: [WeightLogDTO]
    /// Items already re-linked through `foodIdRemap`.
    public var recurringMeals: [RecurringMealDTO]
    public var reminderSettings: ReminderSettingsDTO?
    public var assistantSettings: AssistantSettingsDTO?

    public var skipped: [SkippedRecord]
    /// Number of records to insert per entity, keyed by `BackupEntity.rawValue`. Every entity has a key.
    public var counts: [String: Int]
    /// Backup food id → existing food id, for foods skipped with `barcodeConflict`.
    public var foodIdRemap: [UUID: UUID]

    public init(
        profile: ProfileDTO? = nil, targetSets: [TargetSetDTO] = [], foods: [FoodDTO] = [],
        recipes: [RecipeDTO] = [], diaryEntries: [DiaryEntryDTO] = [],
        waterLogs: [WaterLogDTO] = [], weightLogs: [WeightLogDTO] = [],
        recurringMeals: [RecurringMealDTO] = [], reminderSettings: ReminderSettingsDTO? = nil,
        assistantSettings: AssistantSettingsDTO? = nil, skipped: [SkippedRecord] = [],
        counts: [String: Int] = [:], foodIdRemap: [UUID: UUID] = [:]
    ) {
        self.profile = profile
        self.targetSets = targetSets
        self.foods = foods
        self.recipes = recipes
        self.diaryEntries = diaryEntries
        self.waterLogs = waterLogs
        self.weightLogs = weightLogs
        self.recurringMeals = recurringMeals
        self.reminderSettings = reminderSettings
        self.assistantSettings = assistantSettings
        self.skipped = skipped
        self.counts = counts
        self.foodIdRemap = foodIdRemap
    }

    /// Total number of records that will be inserted.
    public var insertCount: Int { counts.values.reduce(0, +) }
}

public enum MergePlanner {
    /// Plans a merge of `backup` into `existing`. Validates everything, never overwrites an existing id,
    /// and writes nothing.
    public static func plan(backup: SvotaoBackup, existing: any ImportStore) -> MergePlan {
        var builder = Builder(existing: existing)
        builder.run(backup)
        return builder.plan
    }
}

// MARK: - Implementation

private struct Builder {
    let existing: any ImportStore
    var plan = MergePlan()

    // Ids that will exist after the import (store + accepted records of the backup).
    var foodIds: Set<UUID>
    var recipeIds: Set<UUID>
    var barcodeOwner: [String: UUID]
    var foodRemap: [UUID: UUID] = [:]

    init(existing: any ImportStore) {
        self.existing = existing
        self.foodIds = existing.foodIds
        self.recipeIds = existing.recipeIds
        self.barcodeOwner = existing.foodIdByBarcode
    }

    mutating func run(_ backup: SvotaoBackup) {
        planProfile(backup.profile)
        planTargetSets(backup.targetSets)
        planFoods(backup.foods)
        planRecipes(backup.recipes)
        planDiaryEntries(backup.diaryEntries)
        planWaterLogs(backup.waterLogs)
        planWeightLogs(backup.weightLogs)
        planRecurringMeals(backup.recurringMeals)
        planReminderSettings(backup.reminderSettings)
        planAssistantSettings(backup.assistantSettings)

        plan.foodIdRemap = foodRemap
        for entity in BackupEntity.allCases where plan.counts[entity.rawValue] == nil {
            plan.counts[entity.rawValue] = 0
        }
    }

    // MARK: Singletons

    mutating func planProfile(_ profile: ProfileDTO?) {
        guard let profile else { return }
        if existing.hasProfile {
            skip(.profile, profile.id, .alreadyPresent)
        } else {
            plan.profile = profile
            count(.profile, 1)
        }
    }

    mutating func planReminderSettings(_ settings: ReminderSettingsDTO?) {
        guard let settings else { return }
        if existing.hasReminderSettings {
            skip(.reminderSettings, settings.id, .alreadyPresent)
        } else {
            plan.reminderSettings = settings
            count(.reminderSettings, 1)
        }
    }

    mutating func planAssistantSettings(_ settings: AssistantSettingsDTO?) {
        guard let settings else { return }
        if existing.hasAssistantSettings {
            skip(.assistantSettings, settings.id, .alreadyPresent)
        } else {
            plan.assistantSettings = settings
            count(.assistantSettings, 1)
        }
    }

    // MARK: Target sets

    mutating func planTargetSets(_ sets: [TargetSetDTO]) {
        var seen = existing.targetSetIds
        for set in sets {
            if seen.contains(set.id) {
                skip(.targetSets, set.id, .alreadyPresent)
                continue
            }
            guard isValidDay(set.effectiveFrom) else {
                skip(.targetSets, set.id, .invalid("effectiveFrom is not YYYY-MM-DD"), set)
                continue
            }
            seen.insert(set.id)
            plan.targetSets.append(set)
            count(.targetSets, 1)
        }
    }

    // MARK: Foods

    mutating func planFoods(_ foods: [FoodDTO]) {
        for food in foods {
            if foodIds.contains(food.id) {
                skip(.foods, food.id, .alreadyPresent)
                continue
            }
            if let barcode = food.barcode, let owner = barcodeOwner[barcode] {
                // Different id, same barcode: keep the existing food and re-link references to it.
                foodRemap[food.id] = owner
                skip(.foods, food.id, .barcodeConflict, food)
                continue
            }
            foodIds.insert(food.id)
            if let barcode = food.barcode {
                barcodeOwner[barcode] = food.id
            }
            plan.foods.append(food)
            count(.foods, 1)
        }
    }

    /// The id that a reference to `id` resolves to after the import, or `nil` if unknown.
    func resolveFood(_ id: UUID) -> UUID? {
        if let remapped = foodRemap[id] { return remapped }
        return foodIds.contains(id) ? id : nil
    }

    // MARK: Recipes

    mutating func planRecipes(_ recipes: [RecipeDTO]) {
        for recipe in recipes {
            if recipeIds.contains(recipe.id) {
                skip(.recipes, recipe.id, .alreadyPresent)
                continue
            }
            guard !recipe.ingredients.isEmpty else {
                skip(.recipes, recipe.id, .invalid("no ingredients"), recipe)
                continue
            }
            guard recipe.servings >= 1 else {
                skip(.recipes, recipe.id, .invalid("servings must be >= 1"), recipe)
                continue
            }
            var resolved: [RecipeIngredientDTO] = []
            var reason: SkipReason?
            for ingredient in recipe.ingredients {
                guard let foodId = resolveFood(ingredient.foodId) else {
                    reason = .unknownReference
                    break
                }
                guard ingredient.grams > 0 else {
                    reason = .invalid("ingredient grams must be > 0")
                    break
                }
                resolved.append(RecipeIngredientDTO(foodId: foodId, grams: ingredient.grams))
            }
            if let reason {
                skip(.recipes, recipe.id, reason, recipe)
                continue
            }
            var accepted = recipe
            accepted.ingredients = resolved
            recipeIds.insert(recipe.id)
            plan.recipes.append(accepted)
            count(.recipes, 1)
        }
    }

    // MARK: Diary entries

    mutating func planDiaryEntries(_ entries: [DiaryEntryDTO]) {
        var seen = existing.diaryEntryIds
        for entry in entries {
            if seen.contains(entry.id) {
                skip(.diaryEntries, entry.id, .alreadyPresent)
                continue
            }
            if let reason = validateDiary(entry) {
                skip(.diaryEntries, entry.id, reason, entry)
                continue
            }
            var accepted = entry
            if let foodId = entry.foodId {
                guard let resolved = resolveFood(foodId) else {
                    skip(.diaryEntries, entry.id, .unknownReference, entry)
                    continue
                }
                accepted.foodId = resolved
            } else if let recipeId = entry.recipeId, !(recipeIds.contains(recipeId)) {
                skip(.diaryEntries, entry.id, .unknownReference, entry)
                continue
            }
            seen.insert(entry.id)
            plan.diaryEntries.append(accepted)
            count(.diaryEntries, 1)
        }
    }

    private func validateDiary(_ entry: DiaryEntryDTO) -> SkipReason? {
        if (entry.foodId == nil) == (entry.recipeId == nil) {
            return .invalid("exactly one of foodId or recipeId is required")
        }
        if !isValidDay(entry.day) { return .invalid("day is not YYYY-MM-DD") }
        if MealSlot(rawValue: entry.mealSlot) == nil { return .invalid("unknown mealSlot") }
        if QuantityUnit(rawValue: entry.unit) == nil { return .invalid("unknown unit") }
        if !(entry.quantity > 0) { return .invalid("quantity must be > 0") }
        return nil
    }

    // MARK: Water and weight

    mutating func planWaterLogs(_ logs: [WaterLogDTO]) {
        var seen = existing.waterLogIds
        for log in logs {
            if seen.contains(log.id) {
                skip(.waterLogs, log.id, .alreadyPresent)
                continue
            }
            if !isValidDay(log.day) {
                skip(.waterLogs, log.id, .invalid("day is not YYYY-MM-DD"), log)
                continue
            }
            guard log.ml > 0 else {
                skip(.waterLogs, log.id, .invalid("ml must be > 0"), log)
                continue
            }
            seen.insert(log.id)
            plan.waterLogs.append(log)
            count(.waterLogs, 1)
        }
    }

    mutating func planWeightLogs(_ logs: [WeightLogDTO]) {
        var seen = existing.weightLogIds
        for log in logs {
            if seen.contains(log.id) {
                skip(.weightLogs, log.id, .alreadyPresent)
                continue
            }
            // HealthKit weights stay in Health and are never imported.
            if log.source == "healthKit" { continue }
            guard log.source == "svotao" else {
                skip(.weightLogs, log.id, .invalid("source must be svotao"), log)
                continue
            }
            guard isValidDay(log.day) else {
                skip(.weightLogs, log.id, .invalid("day is not YYYY-MM-DD"), log)
                continue
            }
            guard (25...350).contains(log.kg) else {
                skip(.weightLogs, log.id, .invalid("kg must be between 25 and 350"), log)
                continue
            }
            seen.insert(log.id)
            plan.weightLogs.append(log)
            count(.weightLogs, 1)
        }
    }

    // MARK: Recurring meals

    mutating func planRecurringMeals(_ meals: [RecurringMealDTO]) {
        var seen = existing.recurringMealIds
        for meal in meals {
            if seen.contains(meal.id) {
                skip(.recurringMeals, meal.id, .alreadyPresent)
                continue
            }
            if let reason = validateRecurringMeal(meal) {
                skip(.recurringMeals, meal.id, reason, meal)
                continue
            }
            var items: [RecurringMealItemDTO] = []
            var reason: SkipReason?
            for item in meal.items {
                var resolved = item
                if let foodId = item.foodId {
                    guard let id = resolveFood(foodId) else {
                        reason = .unknownReference
                        break
                    }
                    resolved.foodId = id
                } else if let recipeId = item.recipeId, !recipeIds.contains(recipeId) {
                    reason = .unknownReference
                    break
                }
                items.append(resolved)
            }
            if let reason {
                skip(.recurringMeals, meal.id, reason, meal)
                continue
            }
            var accepted = meal
            accepted.items = items
            seen.insert(meal.id)
            plan.recurringMeals.append(accepted)
            count(.recurringMeals, 1)
        }
    }

    private func validateRecurringMeal(_ meal: RecurringMealDTO) -> SkipReason? {
        if MealSlot(rawValue: meal.mealSlot) == nil { return .invalid("unknown mealSlot") }
        guard (1...127).contains(meal.weekdays) else {
            return .invalid("weekdays must be a non-empty Mon–Sun bitmask")
        }
        if meal.items.isEmpty { return .invalid("no items") }
        for item in meal.items {
            if (item.foodId == nil) == (item.recipeId == nil) {
                return .invalid("each item needs exactly one of foodId or recipeId")
            }
            if QuantityUnit(rawValue: item.unit) == nil { return .invalid("unknown unit") }
            if !(item.quantity > 0) { return .invalid("quantity must be > 0") }
        }
        if let day = meal.lastConfirmedDay, !isValidDay(day) {
            return .invalid("lastConfirmedDay is not YYYY-MM-DD")
        }
        return nil
    }

    // MARK: Bookkeeping

    private mutating func count(_ entity: BackupEntity, _ n: Int) {
        plan.counts[entity.rawValue, default: 0] += n
    }

    private mutating func skip<T: Encodable>(
        _ entity: BackupEntity, _ id: UUID, _ reason: SkipReason, _ record: T
    ) {
        plan.skipped.append(
            SkippedRecord(
                entity: entity.rawValue, id: id, reason: reason, rawExcerpt: excerpt(record)))
    }

    private mutating func skip(_ entity: BackupEntity, _ id: UUID, _ reason: SkipReason) {
        plan.skipped.append(SkippedRecord(entity: entity.rawValue, id: id, reason: reason))
    }
}

/// `YYYY-MM-DD` with a plausible month and day. It does not check leap years.
func isValidDay(_ text: String) -> Bool {
    let parts = text.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3,
        parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
        let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return false }
    return year >= 1 && (1...12).contains(month) && (1...31).contains(day)
}

/// First 300 characters of the record as JSON.
private func excerpt<T: Encodable>(_ value: T) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8)
    else { return nil }
    return String(text.prefix(300))
}
