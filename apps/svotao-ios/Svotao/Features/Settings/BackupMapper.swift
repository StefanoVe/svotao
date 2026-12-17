import Foundation
import NutritionCore
import Portability
import SwiftData

/// Maps the SwiftData models to the Portability DTOs and back (contracts/export-format.md).
///
/// Export reads the store. Import plans against an `ImportStoreSnapshot` and applies a `MergePlan`
/// in one transaction in its own `ModelContext`: all records and the `ImportRecord` are saved with a
/// single `save()`, or nothing is saved.
@MainActor
enum BackupMapper {
    /// `ReminderSettings` and `AssistantSettings` have no id in the store. Exports use these fixed ids.
    static let reminderSettingsId = UUID(uuidString: "5E7A1C00-0000-4000-8000-000000000001")!
    static let assistantSettingsId = UUID(uuidString: "5E7A1C00-0000-4000-8000-000000000002")!

    /// Gregorian calendar in the current time zone. `YYYY-MM-DD` is the local calendar day,
    /// written the same way on every device whatever the user's regional calendar is.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func dayString(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Start of the local day for a `YYYY-MM-DD` string, or `nil` if it is malformed.
    static func day(from text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var c = DateComponents()
        c.year = parts[0]
        c.month = parts[1]
        c.day = parts[2]
        return calendar.date(from: c).map { calendar.startOfDay(for: $0) }
    }

    // MARK: - Export

    static func makeBackup(context: ModelContext, appVersion: String, now: Date = .now) throws -> SvotaoBackup {
        let profile = try context.fetch(FetchDescriptor<Profile>()).first
        let reminders = try context.fetch(FetchDescriptor<ReminderSettings>()).first
        let assistant = try context.fetch(FetchDescriptor<AssistantSettings>()).first
        let targets = try context.fetch(FetchDescriptor<TargetSet>())
        let foods = try context.fetch(FetchDescriptor<Food>())
        let recipes = try context.fetch(FetchDescriptor<Recipe>())
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
        let water = try context.fetch(FetchDescriptor<WaterLog>())
        // Only Svotao's own weights: HealthKit weights stay in Health.
        let weights = try context.fetch(FetchDescriptor<WeightLog>())
            .filter { $0.sourceRaw == WeightSource.svotao.rawValue }
        let meals = try context.fetch(FetchDescriptor<RecurringMeal>())

        return SvotaoBackup(
            exportedAt: now,
            appVersion: appVersion,
            profile: profile.map(profileDTO),
            targetSets: targets.map(targetSetDTO),
            foods: foods.map(foodDTO),
            recipes: recipes.map(recipeDTO),
            diaryEntries: entries.map(diaryEntryDTO),
            waterLogs: water.map(waterLogDTO),
            weightLogs: weights.map(weightLogDTO),
            recurringMeals: meals.map(recurringMealDTO),
            reminderSettings: reminders.map { reminderSettingsDTO($0, now: now) },
            assistantSettings: assistant.map { assistantSettingsDTO($0, now: now) })
    }

    private static func profileDTO(_ p: Profile) -> ProfileDTO {
        ProfileDTO(
            id: p.id, createdAt: p.createdAt, updatedAt: p.updatedAt, sex: p.sexRaw,
            birthDate: p.birthDate, heightCm: p.heightCm, activityLevel: p.activityLevelRaw,
            goal: p.goalRaw, weeklyRateKg: p.weeklyRateKg, useActiveEnergy: p.useActiveEnergy,
            healthKitEnabled: p.healthKitEnabled)
    }

    private static func targetSetDTO(_ t: TargetSet) -> TargetSetDTO {
        TargetSetDTO(
            id: t.id, createdAt: t.createdAt, updatedAt: t.updatedAt,
            effectiveFrom: dayString(t.effectiveFrom), kcal: t.kcal, proteinG: t.proteinG,
            carbsG: t.carbsG, fatG: t.fatG, waterMl: t.waterMl, source: t.sourceRaw,
            belowFloorConfirmed: t.belowFloorConfirmed)
    }

    private static func foodDTO(_ f: Food) -> FoodDTO {
        FoodDTO(
            id: f.id, createdAt: f.createdAt, updatedAt: f.updatedAt, name: f.name, brand: f.brand,
            barcode: f.barcode, basis: f.basisRaw, nutrients: f.nutrients, servings: f.servings,
            source: f.sourceRaw, offLastFetched: f.offLastFetched, isFavorite: f.isFavorite,
            isArchived: f.isArchived, consistencyWarning: f.consistencyWarning,
            secondarySource: f.secondarySourceRaw, sourceProductId: f.sourceProductId,
            sourceFetchedAt: f.sourceFetchedAt, lastUsedAt: f.lastUsedAt)
    }

    private static func recipeDTO(_ r: Recipe) -> RecipeDTO {
        let ingredients = r.ingredients.compactMap { ing -> RecipeIngredientDTO? in
            guard let food = ing.food else { return nil }
            return RecipeIngredientDTO(foodId: food.id, grams: ing.grams)
        }
        return RecipeDTO(
            id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, name: r.name,
            ingredients: ingredients, servings: r.servings, cookedWeightG: r.cookedWeightG)
    }

    private static func diaryEntryDTO(_ e: DiaryEntry) -> DiaryEntryDTO {
        DiaryEntryDTO(
            id: e.id, createdAt: e.createdAt, updatedAt: e.updatedAt, day: dayString(e.day),
            loggedAt: e.loggedAt, mealSlot: e.mealSlotRaw, foodId: e.food?.id, recipeId: e.recipe?.id,
            quantity: e.quantity, unit: e.unitRaw, servingLabel: e.servingLabel,
            nutrientsSnapshot: e.nutrientsSnapshot, origin: e.originRaw, isEstimate: e.isEstimate,
            healthKitSyncVersion: e.healthKitSyncVersion)
    }

    private static func waterLogDTO(_ w: WaterLog) -> WaterLogDTO {
        WaterLogDTO(
            id: w.id, createdAt: w.createdAt, updatedAt: w.updatedAt, day: dayString(w.day),
            loggedAt: w.loggedAt, ml: w.ml, origin: w.originRaw)
    }

    private static func weightLogDTO(_ w: WeightLog) -> WeightLogDTO {
        WeightLogDTO(
            id: w.id, createdAt: w.createdAt, updatedAt: w.updatedAt, day: dayString(w.day),
            measuredAt: w.measuredAt, kg: w.kg, source: w.sourceRaw, healthKitUUID: w.healthKitUUID)
    }

    private static func recurringMealDTO(_ m: RecurringMeal) -> RecurringMealDTO {
        RecurringMealDTO(
            id: m.id, createdAt: m.createdAt, updatedAt: m.updatedAt, name: m.name,
            mealSlot: m.mealSlotRaw, weekdays: m.weekdays,
            items: m.items.map { item in
                RecurringMealItemDTO(
                    foodId: item.foodId, recipeId: item.recipeId, quantity: item.quantity,
                    unit: item.unit.rawValue, servingLabel: item.servingLabel)
            },
            isActive: m.isActive,
            lastConfirmedDay: m.lastConfirmedDay.map(dayString))
    }

    private static func reminderSettingsDTO(_ r: ReminderSettings, now: Date) -> ReminderSettingsDTO {
        var weighIn: WeighInReminderDTO?
        if let weekday = r.weighInWeekday, let minute = r.weighInMinute {
            weighIn = WeighInReminderDTO(weekday: weekday, minuteOfDay: minute)
        }
        return ReminderSettingsDTO(
            id: reminderSettingsId, createdAt: now, updatedAt: now,
            mealRemindersEnabled: r.mealRemindersEnabled,
            waterRemindersEnabled: r.waterRemindersEnabled, weighInReminder: weighIn,
            quietHours: QuietHoursDTO(startMinute: r.quietStartMinute, endMinute: r.quietEndMinute))
    }

    private static func assistantSettingsDTO(_ a: AssistantSettings, now: Date) -> AssistantSettingsDTO {
        AssistantSettingsDTO(
            id: assistantSettingsId, createdAt: now, updatedAt: now,
            freeTextEnabled: a.freeTextEnabled, diaryQuestionsEnabled: a.diaryQuestionsEnabled)
    }

    // MARK: - Snapshot for the planner

    /// Every id in the store, with no filters (archived foods included), so the planner never overwrites.
    static func snapshot(context: ModelContext) throws -> ImportStoreSnapshot {
        let foods = try context.fetch(FetchDescriptor<Food>())
        var barcodes: [String: UUID] = [:]
        for food in foods {
            if let barcode = food.barcode { barcodes[barcode] = food.id }
        }
        let targetIds = Set(try context.fetch(FetchDescriptor<TargetSet>()).map(\.id))
        let recipeIds = Set(try context.fetch(FetchDescriptor<Recipe>()).map(\.id))
        let entryIds = Set(try context.fetch(FetchDescriptor<DiaryEntry>()).map(\.id))
        let waterIds = Set(try context.fetch(FetchDescriptor<WaterLog>()).map(\.id))
        let weightIds = Set(try context.fetch(FetchDescriptor<WeightLog>()).map(\.id))
        let mealIds = Set(try context.fetch(FetchDescriptor<RecurringMeal>()).map(\.id))
        let hasProfile = try context.fetchCount(FetchDescriptor<Profile>()) > 0
        let hasReminders = try context.fetchCount(FetchDescriptor<ReminderSettings>()) > 0
        let hasAssistant = try context.fetchCount(FetchDescriptor<AssistantSettings>()) > 0
        return ImportStoreSnapshot(
            targetSetIds: targetIds,
            foodIds: Set(foods.map(\.id)),
            recipeIds: recipeIds,
            diaryEntryIds: entryIds,
            waterLogIds: waterIds,
            weightLogIds: weightIds,
            recurringMealIds: mealIds,
            foodIdByBarcode: barcodes,
            hasProfile: hasProfile,
            hasReminderSettings: hasReminders,
            hasAssistantSettings: hasAssistant)
    }

    // MARK: - Import

    /// Inserts `plan` and an `ImportRecord` in one transaction. Returns the saved record.
    /// On any error the transaction is rolled back and the store is unchanged.
    @discardableResult
    static func apply(_ plan: MergePlan, fileName: String, container: ModelContainer) throws -> ImportRecord {
        // A separate context without autosave: nothing reaches the store before the single save().
        let context = ModelContext(container)
        context.autosaveEnabled = false
        do {
            let record = try insertAll(plan, fileName: fileName, into: context)
            try context.save()
            return record
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func insertAll(
        _ plan: MergePlan, fileName: String, into context: ModelContext
    ) throws -> ImportRecord {
        var counts = plan.counts
        var skipped = plan.skipped

        if let dto = plan.profile {
            context.insert(makeProfile(dto))
        }

        // effectiveFrom is unique in the store, and the planner does not check it. A collision would
        // overwrite an existing target set, so the record is skipped instead.
        var takenDays = Set(try context.fetch(FetchDescriptor<TargetSet>()).map(\.effectiveFrom))
        for dto in plan.targetSets {
            let target = try makeTargetSet(dto)
            guard takenDays.insert(target.effectiveFrom).inserted else {
                skipped.append(SkippedRecord(
                    entity: BackupEntity.targetSets.rawValue, id: dto.id,
                    reason: .invalid("esiste già un obiettivo per questo giorno")))
                counts[BackupEntity.targetSets.rawValue, default: 1] -= 1
                continue
            }
            context.insert(target)
        }

        var foods = index(try context.fetch(FetchDescriptor<Food>()), by: \.id)
        for dto in plan.foods {
            let food = try makeFood(dto)
            context.insert(food)
            foods[food.id] = food
        }

        var recipes = index(try context.fetch(FetchDescriptor<Recipe>()), by: \.id)
        // Foods skipped as `barcodeConflict` are read through `foodIdRemap`.
        func food(_ id: UUID) throws -> Food {
            guard let food = foods[plan.foodIdRemap[id] ?? id] else {
                throw BackupMapperError.missingReference
            }
            return food
        }
        for dto in plan.recipes {
            let recipe = Recipe(name: dto.name, servings: dto.servings, cookedWeightG: dto.cookedWeightG)
            recipe.id = dto.id
            recipe.createdAt = dto.createdAt
            recipe.updatedAt = dto.updatedAt
            context.insert(recipe)
            for ingredient in dto.ingredients {
                let link = RecipeIngredient(food: try food(ingredient.foodId), grams: ingredient.grams)
                context.insert(link)
                link.recipe = recipe
            }
            recipes[recipe.id] = recipe
        }

        // Newest loggedAt per imported food, used to backfill lastUsedAt when the file has none.
        var newestLogByFood: [UUID: Date] = [:]
        for dto in plan.diaryEntries {
            guard let day = day(from: dto.day), let slot = MealSlot(rawValue: dto.mealSlot),
                let unit = QuantityUnit(rawValue: dto.unit), let origin = EntryOrigin(rawValue: dto.origin),
                dto.quantity > 0
            else { throw BackupMapperError.invalidRecord("voce del diario") }
            let foodRef = try dto.foodId.map(food)
            let recipeRef = try dto.recipeId.map { id -> Recipe in
                guard let recipe = recipes[id] else { throw BackupMapperError.missingReference }
                return recipe
            }
            guard (foodRef == nil) != (recipeRef == nil) else {
                throw BackupMapperError.invalidRecord("voce del diario senza alimento o ricetta")
            }
            let entry = DiaryEntry(
                day: day, mealSlot: slot, food: foodRef, recipe: recipeRef, quantity: dto.quantity,
                unit: unit, servingLabel: dto.servingLabel, nutrientsSnapshot: dto.nutrientsSnapshot,
                origin: origin, isEstimate: dto.isEstimate)
            entry.id = dto.id
            entry.createdAt = dto.createdAt
            entry.updatedAt = dto.updatedAt
            entry.loggedAt = dto.loggedAt
            entry.healthKitSyncVersion = dto.healthKitSyncVersion
            context.insert(entry)
            if let foodRef {
                newestLogByFood[foodRef.id] = max(newestLogByFood[foodRef.id] ?? .distantPast, dto.loggedAt)
            }
        }

        // Backfill lastUsedAt for imported foods that have none (contracts/export-format-amendment.md).
        // Done here, in the same context, instead of FoodRepository.backfillLastUsedAt(): that method
        // saves its own context, which would commit before the single save() of this import.
        for dto in plan.foods where dto.lastUsedAt == nil {
            guard let food = foods[dto.id], food.lastUsedAt == nil else { continue }
            food.lastUsedAt = newestLogByFood[food.id]
        }

        for dto in plan.waterLogs {
            guard let day = day(from: dto.day), let origin = EntryOrigin(rawValue: dto.origin), dto.ml > 0
            else { throw BackupMapperError.invalidRecord("acqua") }
            let log = WaterLog(day: day, ml: dto.ml, origin: origin)
            log.id = dto.id
            log.createdAt = dto.createdAt
            log.updatedAt = dto.updatedAt
            log.loggedAt = dto.loggedAt
            context.insert(log)
        }

        for dto in plan.weightLogs {
            guard let day = day(from: dto.day) else { throw BackupMapperError.invalidRecord("peso") }
            let log = WeightLog(
                day: day, measuredAt: dto.measuredAt, kg: dto.kg, source: .svotao,
                healthKitUUID: dto.healthKitUUID)
            log.id = dto.id
            log.createdAt = dto.createdAt
            log.updatedAt = dto.updatedAt
            context.insert(log)
        }

        for dto in plan.recurringMeals {
            guard let slot = MealSlot(rawValue: dto.mealSlot) else {
                throw BackupMapperError.invalidRecord("pasto ricorrente")
            }
            var items: [RecurringItem] = []
            for item in dto.items {
                guard let unit = QuantityUnit(rawValue: item.unit) else {
                    throw BackupMapperError.invalidRecord("pasto ricorrente")
                }
                var foodId = item.foodId
                if let id = item.foodId { foodId = try food(id).id }
                if let id = item.recipeId, recipes[id] == nil { throw BackupMapperError.missingReference }
                items.append(RecurringItem(
                    foodId: foodId, recipeId: item.recipeId, quantity: item.quantity, unit: unit,
                    servingLabel: item.servingLabel))
            }
            let meal = RecurringMeal(name: dto.name, mealSlot: slot, weekdays: dto.weekdays, items: items)
            meal.id = dto.id
            meal.createdAt = dto.createdAt
            meal.updatedAt = dto.updatedAt
            meal.isActive = dto.isActive
            meal.lastConfirmedDay = dto.lastConfirmedDay.flatMap(day(from:))
            context.insert(meal)
        }

        if let dto = plan.reminderSettings {
            let settings = ReminderSettings()
            settings.mealRemindersEnabled = dto.mealRemindersEnabled
            settings.waterRemindersEnabled = dto.waterRemindersEnabled
            settings.weighInWeekday = dto.weighInReminder?.weekday
            settings.weighInMinute = dto.weighInReminder?.minuteOfDay
            if let quiet = dto.quietHours {
                settings.quietStartMinute = quiet.startMinute
                settings.quietEndMinute = quiet.endMinute
            }
            context.insert(settings)
        }

        if let dto = plan.assistantSettings {
            let settings = AssistantSettings()
            settings.freeTextEnabled = dto.freeTextEnabled
            settings.diaryQuestionsEnabled = dto.diaryQuestionsEnabled
            context.insert(settings)
        }

        let record = ImportRecord(
            kind: "svotaoBackup", fileName: fileName, counts: counts,
            skippedSummary: skipped.map(describe))
        context.insert(record)
        return record
    }

    private static func index<T: PersistentModel>(_ models: [T], by key: KeyPath<T, UUID>) -> [UUID: T] {
        Dictionary(models.map { ($0[keyPath: key], $0) }, uniquingKeysWith: { first, _ in first })
    }

    private static func makeProfile(_ dto: ProfileDTO) -> Profile {
        let profile = Profile(
            sex: dto.sex, birthDate: dto.birthDate, heightCm: dto.heightCm,
            activityLevel: dto.activityLevel, goal: dto.goal, weeklyRateKg: dto.weeklyRateKg)
        profile.id = dto.id
        profile.createdAt = dto.createdAt
        profile.updatedAt = dto.updatedAt
        profile.useActiveEnergy = dto.useActiveEnergy
        profile.healthKitEnabled = dto.healthKitEnabled
        return profile
    }

    private static func makeTargetSet(_ dto: TargetSetDTO) throws -> TargetSet {
        guard let from = day(from: dto.effectiveFrom), let source = TargetSource(rawValue: dto.source)
        else { throw BackupMapperError.invalidRecord("obiettivo") }
        let target = TargetSet(
            effectiveFrom: from, kcal: dto.kcal, proteinG: dto.proteinG, carbsG: dto.carbsG,
            fatG: dto.fatG, waterMl: dto.waterMl, source: source,
            belowFloorConfirmed: dto.belowFloorConfirmed)
        target.id = dto.id
        target.createdAt = dto.createdAt
        target.updatedAt = dto.updatedAt
        return target
    }

    private static func makeFood(_ dto: FoodDTO) throws -> Food {
        guard let basis = Basis(rawValue: dto.basis), let source = FoodSource(rawValue: dto.source)
        else { throw BackupMapperError.invalidRecord("alimento") }
        let food = Food(
            name: dto.name, brand: dto.brand, barcode: dto.barcode, basis: basis,
            nutrients: dto.nutrients, servings: dto.servings, source: source,
            consistencyWarning: dto.consistencyWarning)
        food.id = dto.id
        food.createdAt = dto.createdAt
        food.updatedAt = dto.updatedAt
        food.offLastFetched = dto.offLastFetched
        food.isFavorite = dto.isFavorite
        food.isArchived = dto.isArchived
        food.secondarySourceRaw = dto.secondarySource
        food.sourceProductId = dto.sourceProductId
        food.sourceFetchedAt = dto.sourceFetchedAt
        food.lastUsedAt = dto.lastUsedAt
        return food
    }

    // MARK: - Skipped records, in Italian

    static func label(for entity: BackupEntity) -> String {
        switch entity {
        case .profile: String(localized: "Profilo")
        case .targetSets: String(localized: "Obiettivi")
        case .foods: String(localized: "Alimenti")
        case .recipes: String(localized: "Ricette")
        case .diaryEntries: String(localized: "Diario")
        case .waterLogs: String(localized: "Acqua")
        case .weightLogs: String(localized: "Pesi")
        case .recurringMeals: String(localized: "Pasti ricorrenti")
        case .reminderSettings: String(localized: "Promemoria")
        case .assistantSettings: String(localized: "Assistente")
        }
    }

    static func describe(_ record: SkippedRecord) -> String {
        let entity = BackupEntity(rawValue: record.entity).map(label(for:)) ?? record.entity
        return "\(entity): \(reasonText(record.reason))"
    }

    static func reasonText(_ reason: SkipReason) -> String {
        switch reason {
        case .alreadyPresent: String(localized: "già presente, non sovrascritto")
        case .barcodeConflict: String(localized: "codice a barre già in archivio, collegato all'alimento esistente")
        case .invalid(let detail): String(localized: "non valido: \(detail)")
        case .unknownReference: String(localized: "riferisce un alimento o una ricetta mancanti")
        }
    }
}

enum BackupMapperError: LocalizedError {
    case missingReference
    case invalidRecord(String)

    var errorDescription: String? {
        switch self {
        case .missingReference:
            String(localized: "Il backup fa riferimento a un alimento o a una ricetta che non esistono.")
        case .invalidRecord(let kind):
            String(localized: "Il backup contiene un dato non valido (\(kind)). Nessun dato è stato importato.")
        }
    }
}
