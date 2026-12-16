import Foundation
import HealthKit

/// Writes each diary entry to Health as one `.food` correlation (FR-034, research R7).
///
/// Every member sample and the correlation carry the same sync identifier (`svotao-entry-<id>`)
/// and sync version (`DiaryEntry.healthKitSyncVersion`). Saving a higher version replaces the
/// previous one, and deleting by the identifier removes the whole meal.
@MainActor
final class HealthMealWriter {
    private let store: HKHealthStore

    init(store: HKHealthStore = HealthService.shared.store) {
        self.store = store
    }

    /// Saves the correlation for one entry. A no-op when Health is unavailable or not writable.
    func save(_ plan: HealthMapping.MealPlan) async throws {
        guard HealthService.shared.canWrite else { return }
        let metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: plan.syncIdentifier,
            HKMetadataKeySyncVersion: plan.syncVersion,
        ]
        let members = plan.samples.map { sample -> HKQuantitySample in
            HKQuantitySample(
                type: Self.quantityType(for: sample.kind),
                quantity: HKQuantity(unit: Self.unit(for: sample.kind), doubleValue: sample.value),
                start: plan.date, end: plan.date, metadata: metadata)
        }
        let correlation = HKCorrelation(
            type: HealthTypes.food, start: plan.date, end: plan.date,
            objects: Set(members), metadata: metadata)
        try await store.save(correlation)
    }

    /// Deletes the correlation and its members for one entry (FR-034). Other apps' data is untouched
    /// because the predicate matches only this sync identifier.
    func delete(entryId: UUID) async throws {
        guard HealthService.shared.canWrite else { return }
        let identifier = HealthMapping.mealSyncIdentifier(entryId: entryId)
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeySyncIdentifier, operatorType: .equalTo, value: identifier)
        _ = try await store.deleteObjects(of: HealthTypes.food, predicate: predicate)
        for kind in HealthMapping.NutrientKind.allCases {
            _ = try await store.deleteObjects(of: Self.quantityType(for: kind), predicate: predicate)
        }
    }

    static func quantityType(for kind: HealthMapping.NutrientKind) -> HKQuantityType {
        switch kind {
        case .energy: HealthTypes.dietaryEnergy
        case .protein: HealthTypes.dietaryProtein
        case .carbs: HealthTypes.dietaryCarbs
        case .fat: HealthTypes.dietaryFat
        }
    }

    static func unit(for kind: HealthMapping.NutrientKind) -> HKUnit {
        switch kind {
        case .energy: .kilocalorie()
        case .protein, .carbs, .fat: .gram()
        }
    }
}
