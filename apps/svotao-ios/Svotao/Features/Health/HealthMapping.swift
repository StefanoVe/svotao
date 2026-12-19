import Foundation
import NutritionCore

enum HealthMapping {
    static let mealPrefix = "svotao-entry-"
    static let weightPrefix = "svotao-weight-"

    static func mealSyncIdentifier(entryId: UUID) -> String { mealPrefix + entryId.uuidString }
    static func weightSyncIdentifier(weightId: UUID) -> String { weightPrefix + weightId.uuidString }

    enum NutrientKind: String, CaseIterable, Sendable {
        case energy
        case protein
        case carbs
        case fat
    }

    struct MealSample: Equatable, Sendable {
        let kind: NutrientKind
        let value: Double
    }

    struct MealPlan: Equatable, Sendable {
        let syncIdentifier: String
        let syncVersion: Int
        let date: Date
        let samples: [MealSample]

        func value(for kind: NutrientKind) -> Double? {
            samples.first { $0.kind == kind }?.value
        }
    }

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

    struct HealthWeightSample: Equatable, Sendable {
        let uuid: UUID
        let measuredAt: Date
        let kg: Double
        let isOwnSource: Bool
    }

    struct WeightImportPlan: Equatable, Sendable {
        let upserts: [HealthWeightSample]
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

    struct SvotaoWeight: Equatable, Sendable {
        let id: UUID
        let kg: Double
        let measuredAt: Date
    }

    struct WeightWritePlan: Equatable, Sendable {
        let toSave: [SvotaoWeight]
        let toDeleteSyncIdentifiers: Set<String>
    }

    static func weightWritePlan(weights: [SvotaoWeight], existingSyncIdentifiers: Set<String>) -> WeightWritePlan {
        let expected = Set(weights.map { weightSyncIdentifier(weightId: $0.id) })
        let toSave = weights.filter { !existingSyncIdentifiers.contains(weightSyncIdentifier(weightId: $0.id)) }
        let stale = existingSyncIdentifiers.filter { $0.hasPrefix(weightPrefix) && !expected.contains($0) }
        return WeightWritePlan(toSave: toSave, toDeleteSyncIdentifiers: stale)
    }
}
