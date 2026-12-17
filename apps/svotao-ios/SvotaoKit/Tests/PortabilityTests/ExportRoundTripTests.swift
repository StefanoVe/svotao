import Foundation
import NutritionCore
import Testing
@testable import Portability

// MARK: - Synthetic data

/// Deterministic 90-day backup: 3 entries/day, 6 foods, 1 recipe, waters, weights, a recurring meal.
enum SyntheticBackup {
    static let days = 90
    static let foodCount = 6
    static let barcodedFoodId = uuid(2, 0)

    static let now = Date(timeIntervalSince1970: 1_781_000_000)  // whole seconds: exact ISO round trip

    static func uuid(_ kind: Int, _ n: Int) -> UUID {
        func hex(_ v: Int, _ width: Int) -> String {
            let s = String(v, radix: 16, uppercase: true)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return UUID(uuidString: "00000000-0000-4000-8000-\(hex(kind, 2))\(hex(n, 10))")!
    }

    static func day(_ offset: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 17))!
        let date = calendar.date(byAdding: .day, value: offset, to: start)!
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ v: Int?) -> String {
            let s = String(v ?? 0)
            return s.count < 2 ? "0" + s : s
        }
        return "\(c.year ?? 0)-\(pad(c.month))-\(pad(c.day))"
    }

    static func make() -> SvotaoBackup {
        let profile = ProfileDTO(
            id: uuid(1, 1), createdAt: now, updatedAt: now, sex: "female",
            birthDate: Date(timeIntervalSince1970: 641_520_000), heightCm: 168,
            activityLevel: "moderate", goal: "lose", weeklyRateKg: 0.5,
            useActiveEnergy: false, healthKitEnabled: false)

        let targetSets = [0, 30, 60].enumerated().map { index, offset in
            TargetSetDTO(
                id: uuid(2, 100 + index), createdAt: now, updatedAt: now, effectiveFrom: day(offset),
                kcal: 1800 - index * 50, proteinG: 120, carbsG: 180, fatG: 60, waterMl: 2000,
                source: "computed", belowFloorConfirmed: false)
        }

        let foods = (0..<foodCount).map { i in
            FoodDTO(
                id: uuid(2, i), createdAt: now, updatedAt: now, name: "Food \(i)",
                brand: i.isMultiple(of: 2) ? "Brand \(i)" : nil,
                barcode: i == 0 ? "8000000000017" : nil, basis: "per100g",
                nutrients: Nutrients(
                    kcal: 100 + Double(i), kj: nil, fat: 5, carbs: 10, protein: 8, salt: 0.25),
                servings: [Serving(label: "portion", grams: 150)], source: "manual",
                isFavorite: i == 1, isArchived: i == 5)
        }

        let recipe = RecipeDTO(
            id: uuid(3, 1), createdAt: now, updatedAt: now, name: "Porridge",
            ingredients: [
                RecipeIngredientDTO(foodId: uuid(2, 0), grams: 80),
                RecipeIngredientDTO(foodId: uuid(2, 1), grams: 200),
            ],
            servings: 2, cookedWeightG: 450)

        var diaryEntries: [DiaryEntryDTO] = []
        for d in 0..<days {
            let slots: [MealSlot] = [.breakfast, .lunch, .dinner]
            for k in 0..<3 {
                let isRecipe = k == 2
                diaryEntries.append(
                    DiaryEntryDTO(
                        id: uuid(4, d * 3 + k), createdAt: now, updatedAt: now, day: day(d),
                        loggedAt: now.addingTimeInterval(Double(d * 86_400 + k * 3_600)),
                        mealSlot: slots[k].rawValue,
                        foodId: isRecipe ? nil : uuid(2, (d + k) % foodCount),
                        recipeId: isRecipe ? recipe.id : nil,
                        quantity: isRecipe ? 1 : 100, unit: isRecipe ? "serving" : "g",
                        servingLabel: nil,
                        nutrientsSnapshot: Nutrients(
                            kcal: 150 + Double(k), fat: 5, carbs: 20, protein: 9),
                        origin: isRecipe ? "copy" : "search", isEstimate: false,
                        healthKitSyncVersion: 0))
            }
        }

        var waterLogs: [WaterLogDTO] = []
        for d in 0..<days {
            for k in 0..<2 {
                waterLogs.append(
                    WaterLogDTO(
                        id: uuid(5, d * 2 + k), createdAt: now, updatedAt: now, day: day(d),
                        loggedAt: now.addingTimeInterval(Double(d * 86_400 + k * 7_200)),
                        ml: k == 0 ? 250 : 500, origin: "manual"))
            }
        }

        let weightLogs = (0..<days).filter { $0 % 2 == 0 }.map { d in
            WeightLogDTO(
                id: uuid(6, d), createdAt: now, updatedAt: now, day: day(d),
                measuredAt: now.addingTimeInterval(Double(d * 86_400)),
                kg: 72.5 - Double(d) * 0.05, source: "svotao", healthKitUUID: nil)
        }

        let recurring = RecurringMealDTO(
            id: uuid(7, 1), createdAt: now, updatedAt: now, name: "Weekday breakfast",
            mealSlot: "breakfast", weekdays: 0b0011111,
            items: [
                RecurringMealItemDTO(foodId: uuid(2, 0), quantity: 150, unit: "g"),
                RecurringMealItemDTO(recipeId: recipe.id, quantity: 1, unit: "serving"),
            ],
            isActive: true, lastConfirmedDay: day(days - 1))

        return SvotaoBackup(
            exportedAt: now, appVersion: "1.0", profile: profile, targetSets: targetSets,
            foods: foods, recipes: [recipe], diaryEntries: diaryEntries, waterLogs: waterLogs,
            weightLogs: weightLogs, recurringMeals: [recurring],
            reminderSettings: ReminderSettingsDTO(
                id: uuid(8, 1), createdAt: now, updatedAt: now, mealRemindersEnabled: true,
                waterRemindersEnabled: true,
                weighInReminder: WeighInReminderDTO(weekday: 1, minuteOfDay: 420),
                quietHours: QuietHoursDTO(startMinute: 1320, endMinute: 420)),
            assistantSettings: AssistantSettingsDTO(
                id: uuid(9, 1), createdAt: now, updatedAt: now, freeTextEnabled: true,
                diaryQuestionsEnabled: false))
    }

    /// Every id in the backup, as an existing store would hold it.
    static func fullStore(of backup: SvotaoBackup) -> ImportStoreSnapshot {
        var barcodes: [String: UUID] = [:]
        for food in backup.foods {
            if let barcode = food.barcode { barcodes[barcode] = food.id }
        }
        return ImportStoreSnapshot(
            targetSetIds: Set(backup.targetSets.map(\.id)),
            foodIds: Set(backup.foods.map(\.id)),
            recipeIds: Set(backup.recipes.map(\.id)),
            diaryEntryIds: Set(backup.diaryEntries.map(\.id)),
            waterLogIds: Set(backup.waterLogs.map(\.id)),
            weightLogIds: Set(backup.weightLogs.map(\.id)),
            recurringMealIds: Set(backup.recurringMeals.map(\.id)),
            foodIdByBarcode: barcodes,
            hasProfile: backup.profile != nil,
            hasReminderSettings: backup.reminderSettings != nil,
            hasAssistantSettings: backup.assistantSettings != nil)
    }
}

// MARK: - Helpers

private func decodeFailure(_ data: Data) -> BackupError? {
    do {
        _ = try SvotaoBackupCodec.decode(data)
        return nil
    } catch {
        return error
    }
}

private func totalRecords(_ backup: SvotaoBackup) -> Int {
    backup.targetSets.count + backup.foods.count + backup.recipes.count
        + backup.diaryEntries.count + backup.waterLogs.count + backup.weightLogs.count
        + backup.recurringMeals.count
        + (backup.profile == nil ? 0 : 1) + (backup.reminderSettings == nil ? 0 : 1)
        + (backup.assistantSettings == nil ? 0 : 1)
}

// MARK: - Round trip

@Test func ninetyDayBackupRoundTripsExactly() throws {
    let backup = SyntheticBackup.make()
    #expect(backup.diaryEntries.count == 270)

    let data = try SvotaoBackupCodec.encode(backup)
    let decoded = try SvotaoBackupCodec.decode(data)

    #expect(decoded == backup)
    #expect(decoded.format == "svotao-backup")
    #expect(decoded.schemaVersion == 1)
}

@Test func encodedDocumentUsesContractKeys() throws {
    let data = try SvotaoBackupCodec.encode(SyntheticBackup.make())
    let text = try #require(String(data: data, encoding: .utf8))
    #expect(text.contains("\"format\" : \"svotao-backup\""))
    #expect(text.contains("\"schemaVersion\" : 1"))
    #expect(text.contains("\"exportedAt\" : \"2026-"))
    #expect(text.contains("\"diaryEntries\""))
    #expect(text.contains("\"healthKitSyncVersion\""))
}

// MARK: - Planning

@Test func planIntoEmptyStoreInsertsEverything() {
    let backup = SyntheticBackup.make()
    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())

    #expect(plan.skipped.isEmpty)
    #expect(plan.foodIdRemap.isEmpty)
    #expect(plan.counts["diaryEntries"] == 270)
    #expect(plan.counts["foods"] == SyntheticBackup.foodCount)
    #expect(plan.counts["recipes"] == 1)
    #expect(plan.counts["targetSets"] == 3)
    #expect(plan.counts["waterLogs"] == 180)
    #expect(plan.counts["weightLogs"] == 45)
    #expect(plan.counts["recurringMeals"] == 1)
    #expect(plan.counts["profile"] == 1)
    #expect(plan.counts["reminderSettings"] == 1)
    #expect(plan.counts["assistantSettings"] == 1)
    #expect(plan.insertCount == totalRecords(backup))
    #expect(plan.diaryEntries == backup.diaryEntries)
    #expect(plan.foods == backup.foods)
}

@Test func planIntoStoreWithAllIdsSkipsEverythingAsAlreadyPresent() {
    let backup = SyntheticBackup.make()
    let plan = MergePlanner.plan(backup: backup, existing: SyntheticBackup.fullStore(of: backup))

    #expect(plan.insertCount == 0)
    #expect(plan.counts.values.allSatisfy { $0 == 0 })
    #expect(plan.skipped.count == totalRecords(backup))
    #expect(plan.skipped.allSatisfy { $0.reason == .alreadyPresent })
    #expect(plan.foodIdRemap.isEmpty)
}

@Test func barcodeConflictSkipsFoodAndRelinksReferences() {
    let backup = SyntheticBackup.make()
    let existingFoodId = SyntheticBackup.uuid(9, 1)
    let store = ImportStoreSnapshot(
        foodIds: [existingFoodId], foodIdByBarcode: ["8000000000017": existingFoodId])

    let plan = MergePlanner.plan(backup: backup, existing: store)

    #expect(plan.foodIdRemap == [SyntheticBackup.barcodedFoodId: existingFoodId])
    #expect(
        plan.skipped.contains {
            $0.entity == "foods" && $0.id == SyntheticBackup.barcodedFoodId
                && $0.reason == .barcodeConflict
        })
    #expect(plan.foods.allSatisfy { $0.id != SyntheticBackup.barcodedFoodId })

    // Entries that referenced the skipped food now point at the existing one.
    #expect(plan.diaryEntries.allSatisfy { $0.foodId != SyntheticBackup.barcodedFoodId })
    let relinked = plan.diaryEntries.filter { $0.foodId == existingFoodId }
    let original = backup.diaryEntries.filter { $0.foodId == SyntheticBackup.barcodedFoodId }
    #expect(!relinked.isEmpty)
    #expect(relinked.count == original.count)

    // The recipe ingredient and the recurring meal item are re-linked too.
    let ingredient = plan.recipes.first?.ingredients.first
    #expect(ingredient?.foodId == existingFoodId)
    #expect(plan.recurringMeals.first?.items.first?.foodId == existingFoodId)
    #expect(plan.diaryEntries.count == 270)
}

@Test func invalidRecordsAreSkippedWithReasons() {
    var backup = SyntheticBackup.make()
    let unknownFood = SyntheticBackup.uuid(99, 99)

    backup.diaryEntries[0].recipeId = SyntheticBackup.uuid(3, 1)  // both foodId and recipeId
    backup.diaryEntries[1].quantity = 0
    backup.diaryEntries[3].foodId = unknownFood
    backup.waterLogs[0].ml = 0
    backup.weightLogs[0].kg = 400
    backup.weightLogs[1].source = "healthKit"  // dropped, not reported

    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())

    func reason(_ id: UUID, _ entity: String) -> SkipReason? {
        plan.skipped.first { $0.id == id && $0.entity == entity }?.reason
    }
    #expect(reason(backup.diaryEntries[0].id, "diaryEntries") == .invalid("exactly one of foodId or recipeId is required"))
    #expect(reason(backup.diaryEntries[1].id, "diaryEntries") == .invalid("quantity must be > 0"))
    #expect(reason(backup.diaryEntries[3].id, "diaryEntries") == .unknownReference)
    #expect(reason(backup.waterLogs[0].id, "waterLogs") == .invalid("ml must be > 0"))
    #expect(reason(backup.weightLogs[0].id, "weightLogs") == .invalid("kg must be between 25 and 350"))
    #expect(reason(backup.weightLogs[1].id, "weightLogs") == nil)
    #expect(plan.weightLogs.allSatisfy { $0.source == "svotao" })
    #expect(plan.diaryEntries.count == 267)
    #expect(plan.skipped.first { $0.id == backup.diaryEntries[0].id }?.rawExcerpt != nil)
}

// MARK: - Corrupt input

@Test func truncatedJSONIsRejected() throws {
    let data = try SvotaoBackupCodec.encode(SyntheticBackup.make())
    let truncated = data.prefix(data.count / 2)

    let failure = decodeFailure(Data(truncated))
    var isCorrupted = false
    if case .corrupted = failure { isCorrupted = true }
    #expect(isCorrupted)
}

@Test func wrongFormatIsRejected() throws {
    var backup = SyntheticBackup.make()
    backup.format = "some-other-format"
    let data = try SvotaoBackupCodec.encode(backup)

    #expect(decodeFailure(data) == .notAnSvotaoBackup(format: "some-other-format"))
}

@Test func newerSchemaVersionIsRejected() throws {
    var backup = SyntheticBackup.make()
    backup.schemaVersion = 2
    let data = try SvotaoBackupCodec.encode(backup)

    #expect(decodeFailure(data) == .unsupportedSchemaVersion(2))
}

@Test func migrationHookAcceptsCurrentVersion() throws {
    let data = try SvotaoBackupCodec.encode(SyntheticBackup.make())
    #expect(try SvotaoBackupCodec.migrate(from: 1, data: data) == data)
}

// MARK: - Fixture

@Test func decodesSampleV1Fixture() throws {
    let url = try #require(
        Bundle.module.url(forResource: "sample-v1", withExtension: "svotao", subdirectory: "backup"))
    let backup = try SvotaoBackupCodec.decode(try Data(contentsOf: url))

    #expect(backup.schemaVersion == 1)
    #expect(backup.profile?.goal == "lose")
    #expect(backup.targetSets.map(\.kcal) == [1800])
    #expect(backup.foods.first?.barcode == "8000000000017")
    #expect(backup.diaryEntries.first?.nutrientsSnapshot.kcal == 121.25)
    #expect(backup.weightLogs.first?.kg == 72.4)
    #expect(backup.reminderSettings?.quietHours == QuietHoursDTO(startMinute: 1320, endMinute: 420))

    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())
    #expect(plan.skipped.isEmpty)
    #expect(plan.insertCount == 8)
}

// MARK: - Food fields added in 002 (export-format-amendment)

@Test func foodWithMergedSourceFieldsRoundTrips() throws {
    var backup = SyntheticBackup.make()
    backup.foods[0].source = "yazio"
    backup.foods[0].secondarySource = "yazio"
    backup.foods[0].sourceProductId = "fd2a18dd-dd38-4f77-a771-41abc6e5f397"
    backup.foods[0].sourceFetchedAt = SyntheticBackup.now
    backup.foods[0].lastUsedAt = SyntheticBackup.now.addingTimeInterval(-3_600)

    let data = try SvotaoBackupCodec.encode(backup)
    let decoded = try SvotaoBackupCodec.decode(data)

    let food = try #require(decoded.foods.first)
    #expect(food.source == "yazio")
    #expect(food.secondarySource == "yazio")
    #expect(food.sourceProductId == "fd2a18dd-dd38-4f77-a771-41abc6e5f397")
    #expect(food.sourceFetchedAt == SyntheticBackup.now)
    #expect(food.lastUsedAt == SyntheticBackup.now.addingTimeInterval(-3_600))
    #expect(decoded == backup)
    #expect(decoded.schemaVersion == 1)
}

@Test func backupBeforeSchemaAdditionsImportsWithNilNewFields() throws {
    let url = try #require(
        Bundle.module.url(forResource: "sample-v1", withExtension: "svotao", subdirectory: "backup"))
    let backup = try SvotaoBackupCodec.decode(try Data(contentsOf: url))

    #expect(!backup.foods.isEmpty)
    for food in backup.foods {
        #expect(food.secondarySource == nil)
        #expect(food.sourceProductId == nil)
        #expect(food.sourceFetchedAt == nil)
        #expect(food.lastUsedAt == nil)
    }

    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())
    #expect(plan.skipped.isEmpty)
}
