import Foundation
import NutritionCore
import Testing
@testable import Portability

enum SyntheticBackup {
    static let days = 90
    static let foodCount = 6
    static let barcodedFoodId = uuid(2, 0)
    static let now = Date(timeIntervalSince1970: 1_781_000_000)

    static func uuid(_ kind: Int, _ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%02lX%010lX", kind, n))!
    }

    static func day(_ offset: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 17))!
        let c = calendar.dateComponents([.year, .month, .day], from: calendar.date(byAdding: .day, value: offset, to: start)!)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func make() -> SvotaoBackup {
        let profile = ProfileDTO(
            id: uuid(1, 1), createdAt: now, updatedAt: now, sex: "female", birthDate: Date(timeIntervalSince1970: 641_520_000), heightCm: 168,
            activityLevel: "moderate", goal: "lose", weeklyRateKg: 0.5, useActiveEnergy: false, healthKitEnabled: false)
        let targetSets = [0, 30, 60].enumerated().map { index, offset in
            TargetSetDTO(
                id: uuid(2, 100 + index), createdAt: now, updatedAt: now, effectiveFrom: day(offset), kcal: 1800 - index * 50, proteinG: 120, carbsG: 180,
                fatG: 60, waterMl: 2000, source: "computed", belowFloorConfirmed: false)
        }
        let foods = (0..<foodCount).map { i in
            FoodDTO(
                id: uuid(2, i), createdAt: now, updatedAt: now, name: "Food \(i)", brand: i.isMultiple(of: 2) ? "Brand \(i)" : nil,
                barcode: i == 0 ? "8000000000017" : nil, basis: "per100g",
                nutrients: Nutrients(kcal: 100 + Double(i), kj: nil, fat: 5, carbs: 10, protein: 8, salt: 0.25),
                servings: [Serving(label: "portion", grams: 150)], source: "manual", isFavorite: i == 1, isArchived: i == 5)
        }
        let recipe = RecipeDTO(
            id: uuid(3, 1), createdAt: now, updatedAt: now, name: "Porridge",
            ingredients: [RecipeIngredientDTO(foodId: uuid(2, 0), grams: 80), RecipeIngredientDTO(foodId: uuid(2, 1), grams: 200)], servings: 2,
            cookedWeightG: 450)
        let diaryEntries = (0..<days).flatMap { d in (0..<3).map { k in diaryEntry(day: d, k: k, recipe: recipe) } }
        let waterLogs = (0..<days).flatMap { d in (0..<2).map { k in waterLog(day: d, k: k) } }
        let weightLogs = (0..<days).filter { $0 % 2 == 0 }.map { d in
            WeightLogDTO(
                id: uuid(6, d), createdAt: now, updatedAt: now, day: day(d), measuredAt: now.addingTimeInterval(Double(d * 86_400)),
                kg: 72.5 - Double(d) * 0.05, source: "svotao", healthKitUUID: nil)
        }
        let recurring = RecurringMealDTO(
            id: uuid(7, 1), createdAt: now, updatedAt: now, name: "Weekday breakfast", mealSlot: "breakfast", weekdays: 0b0011111,
            items: [
                RecurringMealItemDTO(foodId: uuid(2, 0), quantity: 150, unit: "g"), RecurringMealItemDTO(recipeId: recipe.id, quantity: 1, unit: "serving"),
            ], isActive: true, lastConfirmedDay: day(days - 1))
        let reminders = ReminderSettingsDTO(
            id: uuid(8, 1), createdAt: now, updatedAt: now, mealRemindersEnabled: true, waterRemindersEnabled: true,
            weighInReminder: WeighInReminderDTO(weekday: 1, minuteOfDay: 420), quietHours: QuietHoursDTO(startMinute: 1320, endMinute: 420))
        return SvotaoBackup(
            exportedAt: now, appVersion: "1.0", profile: profile, targetSets: targetSets, foods: foods, recipes: [recipe], diaryEntries: diaryEntries,
            waterLogs: waterLogs, weightLogs: weightLogs, recurringMeals: [recurring], reminderSettings: reminders)
    }

    private static func waterLog(day d: Int, k: Int) -> WaterLogDTO {
        WaterLogDTO(
            id: uuid(5, d * 2 + k), createdAt: now, updatedAt: now, day: day(d),
            loggedAt: now.addingTimeInterval(Double(d * 86_400 + k * 7_200)), ml: k == 0 ? 250 : 500, origin: "manual")
    }

    private static func diaryEntry(day d: Int, k: Int, recipe: RecipeDTO) -> DiaryEntryDTO {
        let isRecipe = k == 2
        let slot: MealSlot = [.breakfast, .lunch, .dinner][k]
        return DiaryEntryDTO(
            id: uuid(4, d * 3 + k), createdAt: now, updatedAt: now, day: day(d),
            loggedAt: now.addingTimeInterval(Double(d * 86_400 + k * 3_600)),
            mealSlot: slot.rawValue, foodId: isRecipe ? nil : uuid(2, (d + k) % foodCount), recipeId: isRecipe ? recipe.id : nil, quantity: isRecipe ? 1 : 100,
            unit: isRecipe ? "serving" : "g", servingLabel: nil, nutrientsSnapshot: Nutrients(kcal: 150 + Double(k), fat: 5, carbs: 20, protein: 9),
            origin: isRecipe ? "copy" : (k == 1 ? "assistant" : "search"), nutritionEstimated: k == 1 && d.isMultiple(of: 2), healthKitSyncVersion: 0)
    }

    static func fullStore(of backup: SvotaoBackup) -> ImportStoreSnapshot {
        let barcodes = Dictionary(backup.foods.compactMap { food in food.barcode.map { ($0, food.id) } }, uniquingKeysWith: { _, last in last })
        return ImportStoreSnapshot(
            targetSetIds: Set(backup.targetSets.map(\.id)), foodIds: Set(backup.foods.map(\.id)), recipeIds: Set(backup.recipes.map(\.id)),
            diaryEntryIds: Set(backup.diaryEntries.map(\.id)), waterLogIds: Set(backup.waterLogs.map(\.id)), weightLogIds: Set(backup.weightLogs.map(\.id)),
            recurringMealIds: Set(backup.recurringMeals.map(\.id)), foodIdByBarcode: barcodes, hasProfile: backup.profile != nil,
            hasReminderSettings: backup.reminderSettings != nil)
    }
}

private func decodeFailure(_ data: Data) -> BackupError? {
    do {
        _ = try SvotaoBackupCodec.decode(data)
        return nil
    } catch {
        return error
    }
}

private func totalRecords(_ backup: SvotaoBackup) -> Int {
    backup.targetSets.count + backup.foods.count + backup.recipes.count + backup.diaryEntries.count + backup.waterLogs.count + backup.weightLogs.count
        + backup.recurringMeals.count + (backup.profile == nil ? 0 : 1) + (backup.reminderSettings == nil ? 0 : 1)
}

private func recordId(_ backup: SvotaoBackup, entity: String, index: Int) -> UUID {
    switch entity {
    case "waterLogs": backup.waterLogs[index].id
    case "weightLogs": backup.weightLogs[index].id
    default: backup.diaryEntries[index].id
    }
}

private func encodedSynthetic() throws -> Data { try SvotaoBackupCodec.encode(SyntheticBackup.make()) }

private func decodeError(mutating mutate: (inout SvotaoBackup) -> Void) throws -> BackupError? {
    var backup = SyntheticBackup.make()
    mutate(&backup)
    return decodeFailure(try SvotaoBackupCodec.encode(backup))
}

private func isTruncatedCorrupted() throws -> Bool {
    let data = try encodedSynthetic()
    if case .corrupted = decodeFailure(Data(data.prefix(data.count / 2))) { return true }
    return false
}

private typealias MutateRow = Row<@Sendable (inout SvotaoBackup) -> Void>

private let roundTripRows: [MutateRow] = [
    .init("ninety-day backup", { _ in }),
    .init("food with merged source fields", { backup in
        backup.foods[0].source = "yazio"
        backup.foods[0].secondarySource = "yazio"
        backup.foods[0].sourceProductId = "fd2a18dd-dd38-4f77-a771-41abc6e5f397"
        backup.foods[0].sourceFetchedAt = SyntheticBackup.now
        backup.foods[0].lastUsedAt = SyntheticBackup.now.addingTimeInterval(-3_600)
    }),
]

@Test(arguments: roundTripRows)
private func backupsRoundTripExactlyWithContractKeys(_ row: MutateRow) throws {
    var backup = SyntheticBackup.make()
    let mutate = row.value
    mutate(&backup)
    #expect(backup.diaryEntries.count == 270)
    let data = try SvotaoBackupCodec.encode(backup)
    let decoded = try SvotaoBackupCodec.decode(data)
    #expect(decoded == backup)
    #expect(decoded.format == "svotao-backup")
    #expect(decoded.schemaVersion == 2)
    let text = try #require(String(data: data, encoding: .utf8))
    for needle in ["\"format\" : \"svotao-backup\"", "\"schemaVersion\" : 2", "\"nutritionEstimated\"", "\"exportedAt\" : \"2026-",
                   "\"diaryEntries\"", "\"healthKitSyncVersion\""] {
        #expect(text.contains(needle), "\(needle)")
    }
    for absent in ["\"isEstimate\"", "assistantSettings"] {
        #expect(!text.contains(absent), "\(absent)")
    }
}

private typealias PlanCountRow = Row<(fullStore: Bool, counts: [String: Int])>

private let planCountRows: [PlanCountRow] = [
    .init("empty store inserts everything", (false, [
        "diaryEntries": 270, "foods": SyntheticBackup.foodCount, "recipes": 1, "targetSets": 3, "waterLogs": 180, "weightLogs": 45, "recurringMeals": 1,
        "profile": 1, "reminderSettings": 1,
    ])),
    .init("store with every id skips everything as already present", (true, [:])),
]

@Test(arguments: planCountRows)
private func importPlanCountsForEmptyAndFullStores(_ row: PlanCountRow) {
    let value = row.value
    let backup = SyntheticBackup.make()
    let existing = value.fullStore ? SyntheticBackup.fullStore(of: backup) : ImportStoreSnapshot()
    let plan = MergePlanner.plan(backup: backup, existing: existing)

    #expect(plan.foodIdRemap.isEmpty)
    #expect(plan.counts["assistantSettings"] == nil)
    for (key, count) in value.counts { #expect(plan.counts[key] == count, "\(key)") }
    if value.fullStore {
        #expect(plan.insertCount == 0)
        #expect(plan.counts.values.allSatisfy { $0 == 0 })
        #expect(plan.skipped.count == totalRecords(backup))
        #expect(plan.skipped.allSatisfy { $0.reason == .alreadyPresent })
    } else {
        #expect(plan.skipped.isEmpty)
        #expect(plan.insertCount == totalRecords(backup))
        #expect(plan.diaryEntries == backup.diaryEntries)
        #expect(plan.foods == backup.foods)
    }
}

@Test func barcodeConflictSkipsFoodAndRelinksReferences() {
    let backup = SyntheticBackup.make()
    let existingFoodId = SyntheticBackup.uuid(9, 1)
    let store = ImportStoreSnapshot(foodIds: [existingFoodId], foodIdByBarcode: ["8000000000017": existingFoodId])

    let plan = MergePlanner.plan(backup: backup, existing: store)

    #expect(plan.foodIdRemap == [SyntheticBackup.barcodedFoodId: existingFoodId])
    #expect(plan.skipped.contains { $0.entity == "foods" && $0.id == SyntheticBackup.barcodedFoodId && $0.reason == .barcodeConflict })
    #expect(plan.foods.allSatisfy { $0.id != SyntheticBackup.barcodedFoodId })
    #expect(plan.diaryEntries.allSatisfy { $0.foodId != SyntheticBackup.barcodedFoodId })
    let relinked = plan.diaryEntries.filter { $0.foodId == existingFoodId }
    let original = backup.diaryEntries.filter { $0.foodId == SyntheticBackup.barcodedFoodId }
    #expect(!relinked.isEmpty)
    #expect(relinked.count == original.count)
    #expect(plan.recipes.first?.ingredients.first?.foodId == existingFoodId)
    #expect(plan.recurringMeals.first?.items.first?.foodId == existingFoodId)
    #expect(plan.diaryEntries.count == 270)
}

private typealias InvalidRecordRow = Row<(mutate: @Sendable (inout SvotaoBackup) -> Void, entity: String, index: Int, reason: SkipReason?, hasExcerpt: Bool)>

private let invalidRecordRows: [InvalidRecordRow] = [
    .init("entry with both food and recipe", ({ $0.diaryEntries[0].recipeId = SyntheticBackup.uuid(3, 1) }, "diaryEntries", 0,
                                              .invalid("exactly one of foodId or recipeId is required"), true)),
    .init("zero quantity", ({ $0.diaryEntries[1].quantity = 0 }, "diaryEntries", 1, .invalid("quantity must be > 0"), false)),
    .init("unknown food reference", ({ $0.diaryEntries[3].foodId = SyntheticBackup.uuid(99, 99) }, "diaryEntries", 3, .unknownReference, false)),
    .init("zero water", ({ $0.waterLogs[0].ml = 0 }, "waterLogs", 0, .invalid("ml must be > 0"), false)),
    .init("weight out of range", ({ $0.weightLogs[0].kg = 400 }, "weightLogs", 0, .invalid("kg must be between 25 and 350"), false)),
    .init("healthKit weight is imported, not skipped", ({ $0.weightLogs[1].source = "healthKit" }, "weightLogs", 1, nil, false)),
]

@Test(arguments: invalidRecordRows)
private func invalidRecordsAreSkippedWithReasons(_ row: InvalidRecordRow) {
    let value = row.value
    var backup = SyntheticBackup.make()
    value.mutate(&backup)
    let id = recordId(backup, entity: value.entity, index: value.index)

    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())

    let skip = plan.skipped.first { $0.id == id && $0.entity == value.entity }
    #expect(skip?.reason == value.reason)
    #expect(plan.skipped.count == (value.reason == nil ? 0 : 1))
    if value.hasExcerpt { #expect(skip?.rawExcerpt != nil) }
    #expect(plan.weightLogs.allSatisfy { $0.source == "svotao" })
}

private typealias DocumentRow = Row<@Sendable () throws -> Bool>

private let documentRows: [DocumentRow] = [
    .init("truncated JSON is corrupted", { try isTruncatedCorrupted() }),
    .init("wrong format is rejected", { try decodeError(mutating: { $0.format = "some-other-format" }) == .notAnSvotaoBackup(format: "some-other-format") }),
    .init("newer schema version is rejected", { try decodeError(mutating: { $0.schemaVersion = 3 }) == .unsupportedSchemaVersion(3) }),
    .init("current version passes the migration hook", {
        let data = try encodedSynthetic()
        return try SvotaoBackupCodec.migrate(from: 2, data: data) == data
    }),
]

@Test(arguments: documentRows)
private func documentsAreRejectedOrPassedThrough(_ row: DocumentRow) throws {
    let verify = row.value
    #expect(try verify())
}

private typealias LegacyFixtureRow = Row<(
    fixture: String, diaryCount: Int, estimatedFlags: [Bool], insertCount: Int?, extra: (@Sendable (SvotaoBackup) -> Void)?
)>

private let legacyFixtureRows: [LegacyFixtureRow] = [
    .init("sample v1 imports every record with no estimates", ("sample-v1", 1, [false], 7, { backup in
        #expect(backup.profile?.goal == "lose")
        #expect(backup.targetSets.map(\.kcal) == [1800])
        #expect(backup.foods.first?.barcode == "8000000000017")
        #expect(backup.diaryEntries.first?.nutrientsSnapshot.kcal == 121.25)
        #expect(backup.weightLogs.first?.kg == 72.4)
        #expect(backup.reminderSettings?.quietHours == QuietHoursDTO(startMinute: 1320, endMinute: 420))
        #expect(backup.foods.allSatisfy { $0.secondarySource == nil && $0.sourceProductId == nil })
        #expect(backup.foods.allSatisfy { $0.sourceFetchedAt == nil && $0.lastUsedAt == nil })
    })),
    .init("legacy assistant backup marks only the AI estimate", ("legacy-assistant-v1", 2, [false, true], nil, nil)),
]

@Test(arguments: legacyFixtureRows)
private func legacyFixturesImportWithoutAssistantRecord(_ row: LegacyFixtureRow) throws {
    let value = row.value
    let url = try #require(Bundle.module.url(forResource: value.fixture, withExtension: "svotao", subdirectory: "backup"))
    let backup = try SvotaoBackupCodec.decode(Data(contentsOf: url))
    #expect(backup.schemaVersion == 2)
    #expect(backup.diaryEntries.count == value.diaryCount)
    #expect(backup.diaryEntries.map(\.nutritionEstimated) == value.estimatedFlags)

    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())
    #expect(plan.skipped.isEmpty)
    #expect(plan.counts["assistantSettings"] == nil)
    if let insertCount = value.insertCount { #expect(plan.insertCount == insertCount) }
    value.extra?(backup)
}
