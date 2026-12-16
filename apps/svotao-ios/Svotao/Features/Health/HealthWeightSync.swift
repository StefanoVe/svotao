import Foundation
import HealthKit
import OSLog
import SwiftData

/// Two-way weight sync with Health (research R7).
///
/// Import (T079): body mass written by other apps becomes a `WeightLog` with source `.healthKit`.
/// Svotao's own samples are ignored. A day that already has a Svotao weight keeps only the Svotao
/// entry (FR-032).
///
/// Write (T082): each Svotao weight is saved as a `bodyMass` sample with sync identifier
/// `svotao-weight-<WeightLog.id>` and sync version 1. Re-running the write does not duplicate
/// samples, and samples of deleted weights are removed.
@MainActor
final class HealthWeightSync {
    private static let log = Logger(subsystem: "com.svotao.app", category: "HealthWeightSync")

    private let container: ModelContainer
    private let store: HKHealthStore
    private var observer: HKObserverQuery?

    init(container: ModelContainer, store: HKHealthStore = HealthService.shared.store) {
        self.container = container
        self.store = store
    }

    /// Runs an import and a write. Called at start-up, on the observer, and on `DiaryEvents.weightChanged`.
    func refresh() async {
        guard HealthBootstrap.isEnabled(in: container) else { return }
        await importWeights()
        await writeWeights()
    }

    /// Refreshes when Health reports new body mass samples. Background delivery is not enabled.
    func startObserving() {
        guard observer == nil, HealthService.shared.isAvailable else { return }
        let query = HKObserverQuery(sampleType: HealthTypes.bodyMass, predicate: nil) { [weak self] _, completion, error in
            nonisolated(unsafe) let done = completion
            Task { @MainActor in
                if error == nil { await self?.refresh() }
                done()
            }
        }
        store.execute(query)
        observer = query
    }

    // MARK: Import (T079)

    func importWeights() async {
        guard HealthService.shared.isAvailable else { return }
        do {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HealthTypes.bodyMass)], sortDescriptors: [], limit: nil)
            let samples = try await descriptor.result(for: store)
            let kgUnit = HKUnit.gramUnit(with: .kilo)
            let mapped = samples.map { sample in
                HealthMapping.HealthWeightSample(
                    uuid: sample.uuid,
                    measuredAt: sample.startDate,
                    kg: sample.quantity.doubleValue(for: kgUnit),
                    isOwnSource: sample.sourceRevision.source == HKSource.default())
            }

            let context = ModelContext(container)
            let weights = try context.fetch(FetchDescriptor<WeightLog>())
            let svotaoDays = Set(weights.filter { $0.source == .svotao }.map(\.day))
            let healthRows = weights.filter { $0.source == .healthKit }
            let plan = HealthMapping.weightImportPlan(
                samples: mapped, svotaoDays: svotaoDays,
                existingHealthRows: healthRows.compactMap { row in
                    row.healthKitUUID.map { (uuid: $0, day: row.day) }
                })

            for row in healthRows where row.healthKitUUID.map(plan.removeUUIDs.contains) == true {
                context.delete(row)
            }
            for item in plan.upserts {
                let day = Day.start(of: item.measuredAt)
                if let row = healthRows.first(where: { $0.healthKitUUID == item.uuid }) {
                    row.kg = item.kg
                    row.measuredAt = item.measuredAt
                    row.day = day
                } else {
                    context.insert(WeightLog(
                        day: day, measuredAt: item.measuredAt, kg: item.kg,
                        source: .healthKit, healthKitUUID: item.uuid))
                }
            }
            try context.save()
            try TargetRepository(context: context).recomputeIfAutomatic()
        } catch {
            // Denied or failed reads leave the diary as it is (FR-035).
            Self.log.error("Weight import skipped: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Write (T082)

    func writeWeights() async {
        guard HealthService.shared.canWrite else { return }
        do {
            let context = ModelContext(container)
            let weights = try context.fetch(FetchDescriptor<WeightLog>())
                .filter { $0.source == .svotao }
                .map { HealthMapping.SvotaoWeight(id: $0.id, kg: $0.kg, measuredAt: $0.measuredAt) }

            let ownSamples = try await store.ownBodyMassSamples()
            let existing = Set(ownSamples.compactMap { $0.metadata?[HKMetadataKeySyncIdentifier] as? String })
            let plan = HealthMapping.weightWritePlan(weights: weights, existingSyncIdentifiers: existing)

            for sample in ownSamples {
                guard let identifier = sample.metadata?[HKMetadataKeySyncIdentifier] as? String,
                      plan.toDeleteSyncIdentifiers.contains(identifier)
                else { continue }
                try await store.delete(sample)
            }
            let kgUnit = HKUnit.gramUnit(with: .kilo)
            for weight in plan.toSave {
                let sample = HKQuantitySample(
                    type: HealthTypes.bodyMass,
                    quantity: HKQuantity(unit: kgUnit, doubleValue: weight.kg),
                    start: weight.measuredAt, end: weight.measuredAt,
                    metadata: [
                        HKMetadataKeySyncIdentifier: HealthMapping.weightSyncIdentifier(weightId: weight.id),
                        HKMetadataKeySyncVersion: 1,
                    ])
                try await store.save(sample)
            }
        } catch {
            Self.log.error("Weight write skipped: \(error.localizedDescription, privacy: .public)")
        }
    }
}

private extension HKHealthStore {
    /// Body mass samples written by Svotao (source = this app).
    func ownBodyMassSamples() async throws -> [HKQuantitySample] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(
                type: HealthTypes.bodyMass,
                predicate: HKQuery.predicateForObjects(from: HKSource.default()))],
            sortDescriptors: [], limit: nil)
        return try await descriptor.result(for: self)
    }
}
