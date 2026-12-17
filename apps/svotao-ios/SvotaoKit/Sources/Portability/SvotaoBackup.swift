import Foundation
import NutritionCore

// MARK: - Top level

/// The `.svotao` backup document (contracts/export-format.md).
///
/// Enums are stored as their `String` raw values so this module does not depend on the app's
/// SwiftData enums. Days are `YYYY-MM-DD` local calendar days.
public struct SvotaoBackup: Codable, Sendable, Equatable {
    public static let formatName = "svotao-backup"

    public var format: String
    public var schemaVersion: Int
    public var exportedAt: Date
    public var appVersion: String
    public var profile: ProfileDTO?
    public var targetSets: [TargetSetDTO]
    public var foods: [FoodDTO]
    public var recipes: [RecipeDTO]
    public var diaryEntries: [DiaryEntryDTO]
    public var waterLogs: [WaterLogDTO]
    public var weightLogs: [WeightLogDTO]
    public var recurringMeals: [RecurringMealDTO]
    public var reminderSettings: ReminderSettingsDTO?
    public var assistantSettings: AssistantSettingsDTO?

    public init(
        format: String = SvotaoBackup.formatName,
        schemaVersion: Int = SvotaoBackupCodec.currentSchemaVersion,
        exportedAt: Date,
        appVersion: String,
        profile: ProfileDTO? = nil,
        targetSets: [TargetSetDTO] = [],
        foods: [FoodDTO] = [],
        recipes: [RecipeDTO] = [],
        diaryEntries: [DiaryEntryDTO] = [],
        waterLogs: [WaterLogDTO] = [],
        weightLogs: [WeightLogDTO] = [],
        recurringMeals: [RecurringMealDTO] = [],
        reminderSettings: ReminderSettingsDTO? = nil,
        assistantSettings: AssistantSettingsDTO? = nil
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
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
    }
}

// MARK: - Entities (one DTO per data-model.md entity)

/// Profile (singleton). `sex`: female | male. `activityLevel`: sedentary | light | moderate | active | veryActive.
/// `goal`: lose | maintain | gain.
public struct ProfileDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var sex: String
    public var birthDate: Date
    public var heightCm: Double
    public var activityLevel: String
    public var goal: String
    public var weeklyRateKg: Double
    public var useActiveEnergy: Bool
    public var healthKitEnabled: Bool

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, sex: String, birthDate: Date, heightCm: Double,
        activityLevel: String, goal: String, weeklyRateKg: Double, useActiveEnergy: Bool,
        healthKitEnabled: Bool
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.sex = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        self.activityLevel = activityLevel
        self.goal = goal
        self.weeklyRateKg = weeklyRateKg
        self.useActiveEnergy = useActiveEnergy
        self.healthKitEnabled = healthKitEnabled
    }
}

/// One entry of the target history. `source`: computed | manual | adaptiveProposal.
public struct TargetSetDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    /// `YYYY-MM-DD`.
    public var effectiveFrom: String
    public var kcal: Int
    public var proteinG: Int
    public var carbsG: Int
    public var fatG: Int
    public var waterMl: Int
    public var source: String
    public var belowFloorConfirmed: Bool

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, effectiveFrom: String, kcal: Int, proteinG: Int,
        carbsG: Int, fatG: Int, waterMl: Int, source: String, belowFloorConfirmed: Bool
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.effectiveFrom = effectiveFrom
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.waterMl = waterMl
        self.source = source
        self.belowFloorConfirmed = belowFloorConfirmed
    }
}

/// A food. `basis`: per100g | per100ml. `source`: openFoodFacts | labelScan | manual | aiEstimate |
/// yazioImport | backupImport.
public struct FoodDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var name: String
    public var brand: String?
    public var barcode: String?
    public var basis: String
    public var nutrients: Nutrients
    public var servings: [Serving]
    public var source: String
    public var offLastFetched: Date?
    public var isFavorite: Bool
    public var isArchived: Bool
    public var consistencyWarning: Bool
    /// Added in 002 (optional, so older files decode with `nil`). `yazio` when a merged barcode lookup used both sources.
    public var secondarySource: String?
    /// YAZIO `product_id`, or the OFF barcode.
    public var sourceProductId: String?
    /// When the values were last taken from the source.
    public var sourceFetchedAt: Date?
    /// When the food was last logged.
    public var lastUsedAt: Date?

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, name: String, brand: String? = nil,
        barcode: String? = nil, basis: String, nutrients: Nutrients, servings: [Serving] = [],
        source: String, offLastFetched: Date? = nil, isFavorite: Bool = false,
        isArchived: Bool = false, consistencyWarning: Bool = false,
        secondarySource: String? = nil, sourceProductId: String? = nil,
        sourceFetchedAt: Date? = nil, lastUsedAt: Date? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.basis = basis
        self.nutrients = nutrients
        self.servings = servings
        self.source = source
        self.offLastFetched = offLastFetched
        self.isFavorite = isFavorite
        self.isArchived = isArchived
        self.consistencyWarning = consistencyWarning
        self.secondarySource = secondarySource
        self.sourceProductId = sourceProductId
        self.sourceFetchedAt = sourceFetchedAt
        self.lastUsedAt = lastUsedAt
    }

    // Synthesized Codable decodes the optional fields with decodeIfPresent, so files from before 002 import with nil.
}

/// One ingredient of a recipe (`{ food, grams }`).
public struct RecipeIngredientDTO: Codable, Sendable, Equatable {
    public var foodId: UUID
    public var grams: Double

    public init(foodId: UUID, grams: Double) {
        self.foodId = foodId
        self.grams = grams
    }
}

public struct RecipeDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var name: String
    public var ingredients: [RecipeIngredientDTO]
    public var servings: Int
    public var cookedWeightG: Double?

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, name: String,
        ingredients: [RecipeIngredientDTO], servings: Int, cookedWeightG: Double? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.name = name
        self.ingredients = ingredients
        self.servings = servings
        self.cookedWeightG = cookedWeightG
    }
}

/// A logged entry. Exactly one of `foodId` / `recipeId` is set. `mealSlot`: breakfast | lunch | dinner | snack.
/// `unit`: g | ml | serving. `origin`: manual | search | barcode | labelScan | suggestion | copy |
/// recurring | freeText | intent | import.
public struct DiaryEntryDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    /// `YYYY-MM-DD`.
    public var day: String
    public var loggedAt: Date
    public var mealSlot: String
    public var foodId: UUID?
    public var recipeId: UUID?
    public var quantity: Double
    public var unit: String
    public var servingLabel: String?
    public var nutrientsSnapshot: Nutrients
    public var origin: String
    public var isEstimate: Bool
    public var healthKitSyncVersion: Int

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, day: String, loggedAt: Date, mealSlot: String,
        foodId: UUID? = nil, recipeId: UUID? = nil, quantity: Double, unit: String,
        servingLabel: String? = nil, nutrientsSnapshot: Nutrients, origin: String,
        isEstimate: Bool = false, healthKitSyncVersion: Int = 0
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.day = day
        self.loggedAt = loggedAt
        self.mealSlot = mealSlot
        self.foodId = foodId
        self.recipeId = recipeId
        self.quantity = quantity
        self.unit = unit
        self.servingLabel = servingLabel
        self.nutrientsSnapshot = nutrientsSnapshot
        self.origin = origin
        self.isEstimate = isEstimate
        self.healthKitSyncVersion = healthKitSyncVersion
    }
}

public struct WaterLogDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    /// `YYYY-MM-DD`.
    public var day: String
    public var loggedAt: Date
    public var ml: Int
    public var origin: String

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, day: String, loggedAt: Date, ml: Int,
        origin: String
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.day = day
        self.loggedAt = loggedAt
        self.ml = ml
        self.origin = origin
    }
}

/// `source` is `svotao` in exports. HealthKit weights are never exported.
public struct WeightLogDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    /// `YYYY-MM-DD`.
    public var day: String
    public var measuredAt: Date
    public var kg: Double
    public var source: String
    public var healthKitUUID: UUID?

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, day: String, measuredAt: Date, kg: Double,
        source: String, healthKitUUID: UUID? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.day = day
        self.measuredAt = measuredAt
        self.kg = kg
        self.source = source
        self.healthKitUUID = healthKitUUID
    }
}

/// One item of a recurring meal (`{ food | recipe, quantity, unit }`).
public struct RecurringMealItemDTO: Codable, Sendable, Equatable {
    public var foodId: UUID?
    public var recipeId: UUID?
    public var quantity: Double
    public var unit: String
    public var servingLabel: String?

    public init(
        foodId: UUID? = nil, recipeId: UUID? = nil, quantity: Double, unit: String,
        servingLabel: String? = nil
    ) {
        self.foodId = foodId
        self.recipeId = recipeId
        self.quantity = quantity
        self.unit = unit
        self.servingLabel = servingLabel
    }
}

public struct RecurringMealDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var name: String
    public var mealSlot: String
    /// Bitmask Mon–Sun (bit 0 = Monday, bit 6 = Sunday).
    public var weekdays: Int
    public var items: [RecurringMealItemDTO]
    public var isActive: Bool
    /// `YYYY-MM-DD`.
    public var lastConfirmedDay: String?

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, name: String, mealSlot: String, weekdays: Int,
        items: [RecurringMealItemDTO], isActive: Bool, lastConfirmedDay: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.name = name
        self.mealSlot = mealSlot
        self.weekdays = weekdays
        self.items = items
        self.isActive = isActive
        self.lastConfirmedDay = lastConfirmedDay
    }
}

/// Weigh-in reminder: `weekday` 1 = Monday … 7 = Sunday, `minuteOfDay` since local midnight.
public struct WeighInReminderDTO: Codable, Sendable, Equatable {
    public var weekday: Int
    public var minuteOfDay: Int

    public init(weekday: Int, minuteOfDay: Int) {
        self.weekday = weekday
        self.minuteOfDay = minuteOfDay
    }
}

/// Quiet hours as minutes since local midnight. The window may wrap past midnight.
public struct QuietHoursDTO: Codable, Sendable, Equatable {
    public var startMinute: Int
    public var endMinute: Int

    public init(startMinute: Int, endMinute: Int) {
        self.startMinute = startMinute
        self.endMinute = endMinute
    }
}

/// ReminderSettings (singleton).
public struct ReminderSettingsDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var mealRemindersEnabled: Bool
    public var waterRemindersEnabled: Bool
    /// `nil` when the weigh-in reminder is off.
    public var weighInReminder: WeighInReminderDTO?
    public var quietHours: QuietHoursDTO?

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, mealRemindersEnabled: Bool,
        waterRemindersEnabled: Bool, weighInReminder: WeighInReminderDTO? = nil,
        quietHours: QuietHoursDTO? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.mealRemindersEnabled = mealRemindersEnabled
        self.waterRemindersEnabled = waterRemindersEnabled
        self.weighInReminder = weighInReminder
        self.quietHours = quietHours
    }
}

/// AssistantSettings (singleton). Availability of the system model is not stored.
public struct AssistantSettingsDTO: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var freeTextEnabled: Bool
    public var diaryQuestionsEnabled: Bool

    public init(
        id: UUID, createdAt: Date, updatedAt: Date, freeTextEnabled: Bool,
        diaryQuestionsEnabled: Bool
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.freeTextEnabled = freeTextEnabled
        self.diaryQuestionsEnabled = diaryQuestionsEnabled
    }
}

// MARK: - Errors

public enum BackupError: Error, Equatable, Sendable {
    /// `format` is missing or is not `svotao-backup`.
    case notAnSvotaoBackup(format: String?)
    /// The file was written by a newer app version than this one supports.
    case unsupportedSchemaVersion(Int)
    /// Truncated or malformed JSON, or a field that does not match the schema.
    case corrupted(String)
}

// MARK: - Codec

/// Encodes and decodes the `.svotao` document.
public enum SvotaoBackupCodec {
    public static let currentSchemaVersion = 1

    /// Pretty-printed, sorted-keys JSON with ISO 8601 dates (fractional seconds kept).
    public static func encode(_ backup: SvotaoBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(isoString(from: date))
        }
        return try encoder.encode(backup)
    }

    /// Validates the header first (format, schema version), migrates, then decodes the whole document.
    public static func decode(_ data: Data) throws(BackupError) -> SvotaoBackup {
        do {
            let header = try JSONDecoder().decode(Header.self, from: data)
            guard header.format == SvotaoBackup.formatName else {
                throw BackupError.notAnSvotaoBackup(format: header.format)
            }
            guard let version = header.schemaVersion, version >= 1 else {
                throw BackupError.corrupted("missing or invalid schemaVersion")
            }
            guard version <= currentSchemaVersion else {
                throw BackupError.unsupportedSchemaVersion(version)
            }
            let migrated = try migrate(from: version, data: data)
            return try makeDecoder().decode(SvotaoBackup.self, from: migrated)
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.corrupted(String(describing: error))
        }
    }

    /// Migration hook. Brings a document of `version` up to `currentSchemaVersion`, one step at a time.
    /// There is nothing to migrate yet: v1 is the current version.
    public static func migrate(from version: Int, data: Data) throws(BackupError) -> Data {
        switch version {
        case 1:
            return data
        default:
            throw BackupError.unsupportedSchemaVersion(version)
        }
    }

    // MARK: Private

    private struct Header: Decodable {
        let format: String?
        let schemaVersion: Int?
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = date(fromISOString: text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Invalid ISO 8601 date: \(text)")
            }
            return date
        }
        return decoder
    }

    private static func isoString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static func date(fromISOString text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
