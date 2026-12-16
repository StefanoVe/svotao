import Foundation
import NutritionCore

/// Pure mapping between Svotao models and HealthKit payloads (research R7).
/// Contains no HealthKit calls, so it can be unit-tested. `HealthMealWriter` and `HealthWeightSync`
/// turn these plans into HealthKit objects.
enum HealthMapping {
    // MARK: Sync identifiers

    static let mealPrefix = "svotao-entry-"
    static let weightPrefix = "svotao-weight-"

    static func mealSyncIdentifier(entryId: UUID) -> String { mealPrefix + entryId.uuidString }
    static func weightSyncIdentifier(weightId: UUID) -> String { weightPrefix + weightId.uuidString }

    // MARK: Meal correlation

    enum NutrientKind: String, CaseIterable, Sendable {
        case energy   // dietaryEnergyConsumed, kcal
        case protein  // dietaryProtein, g
        case carbs    // dietaryCarbohydrates, g
        case fat      // dietaryFatTotal, g
    }

    struct MealSample: Equatable, Sendable {
        let kind: NutrientKind
        let value: Double
    }

    /// Everything needed to save one `.food` correlation for a diary entry.
    struct MealPlan: Equatable, Sendable {
        let syncIdentifier: String
        let syncVersion: Int
        let date: Date
        let samples: [MealSample]

        func value(for kind: NutrientKind) -> Double? {
            samples.first { $0.kind == kind }?.value
        }
    }

    /// Builds the plan for one entry. `syncVersion` is `DiaryEntry.healthKitSyncVersion`, which
    /// `DiaryRepository.update` increments on each edit, so a save replaces the previous correlation.
    static func mealPlan(entryId: UUID, syncVersion: Int, nutrients: Nutrients, loggedAt: Date) -> MealPlan {
        MealPlan(
            syncIdentifier: mealSyncIdentifier(entryId: entryId),
            syncVersion: syncVersion,
            date: loggedAt,
            samples: [
                MealSample(kind: .energy, value: max(nutrients.kcal, 0)),
                MealSample(kind: .protein, value: max(nutrients.protein, 0)),
                MealSample(kind: .carbs, value: max(nutrients.carbs, 0)),
                MealSample(kind: .fat, value: max(nutrients.fat, 0)),
            ])
    }

    // MARK: Weight import (Health -> Svotao)

    /// A bodyMass sample read from Health. `isOwnSource` is true for samples written by Svotao.
    struct HealthWeightSample: Equatable, Sendable {
        let uuid: UUID
        let measuredAt: Date
        let kg: Double
        let isOwnSource: Bool
    }

    /// The HealthKit-sourced `WeightLog` rows that should exist after an import.
    struct WeightImportPlan: Equatable, Sendable {
        /// One row per day: the latest external sample of each day without a Svotao weight.
        let upserts: [HealthWeightSample]
        /// HealthKit-sourced rows to delete: superseded, or on a day with a Svotao weight (FR-032).
        let removeUUIDs: Set<UUID>
    }

    static func weightImportPlan(
        samples: [HealthWeightSample],
        svotaoDays: Set<Date>,
        existingHealthRows: [(uuid: UUID, day: Date)],
        calendar: Calendar = .current
    ) -> WeightImportPlan {
        var latestByDay: [Date: HealthWeightSample] = [:]
        for sample in samples where !sample.isOwnSource {
            let day = calendar.startOfDay(for: sample.measuredAt)
            guard !svotaoDays.contains(day), WeightLog.kgRange.contains(sample.kg) else { continue }
            if let current = latestByDay[day], current.measuredAt >= sample.measuredAt { continue }
            latestByDay[day] = sample
        }
        let upserts = latestByDay.values.sorted { $0.measuredAt < $1.measuredAt }
        let keep = Set(upserts.map(\.uuid))
        let removed = existingHealthRows.filter { row in
            !keep.contains(row.uuid) || svotaoDays.contains(row.day)
        }.map(\.uuid)
        return WeightImportPlan(upserts: upserts, removeUUIDs: Set(removed))
    }

    // MARK: Weight write (Svotao -> Health)

    /// A Svotao weight to mirror in Health.
    struct SvotaoWeight: Equatable, Sendable {
        let id: UUID
        let kg: Double
        let measuredAt: Date
    }

    struct WeightWritePlan: Equatable, Sendable {
        /// Weights whose sync identifier is not yet in Health.
        let toSave: [SvotaoWeight]
        /// Sync identifiers Svotao wrote earlier that no longer match a Svotao weight.
        let toDeleteSyncIdentifiers: Set<String>
    }

    /// Reconciles Svotao weights with the samples Svotao already wrote. Re-running it does not
    /// duplicate samples, and a deleted or replaced weight is removed from Health.
    static func weightWritePlan(weights: [SvotaoWeight], existingSyncIdentifiers: Set<String>) -> WeightWritePlan {
        let expected = Set(weights.map { weightSyncIdentifier(weightId: $0.id) })
        let toSave = weights.filter { !existingSyncIdentifiers.contains(weightSyncIdentifier(weightId: $0.id)) }
        let stale = existingSyncIdentifiers.filter { $0.hasPrefix(weightPrefix) && !expected.contains($0) }
        return WeightWritePlan(toSave: toSave, toDeleteSyncIdentifiers: stale)
    }
}
