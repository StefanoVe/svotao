import Foundation
import OSLog
import SwiftData

@MainActor
enum HealthBootstrap {
    private static let log = Logger(subsystem: "com.svotao.app", category: "Health")
    private static var started = false
    private static var observing = false
    private static var weightSync: HealthWeightSync?

    static func isEnabled(in container: ModelContainer) -> Bool {
        let context = ModelContext(container)
        guard let profile = try? TargetRepository(context: context).profile() else { return false }
        return profile.healthKitEnabled
    }

    static func start(container: ModelContainer) {
        if !started {
            started = true
            subscribe(container: container)
        }
        guard !observing, isEnabled(in: container), let sync = weightSync else { return }
        observing = true
        sync.startObserving()
        Task { @MainActor in await sync.refresh() }
    }

    private static func subscribe(container: ModelContainer) {
        let writer = HealthMealWriter()
        let sync = HealthWeightSync(container: container)
        weightSync = sync

        DiaryEvents.entryChanged.append { entry, _ in
            guard isEnabled(in: container) else { return }
            let plan = HealthMapping.mealPlan(
                entryId: entry.id, syncVersion: entry.healthKitSyncVersion,
                nutrients: entry.nutrientsSnapshot, loggedAt: entry.loggedAt)
            Task { @MainActor in
                do {
                    try await writer.save(plan)
                } catch {
                    log.error("Meal write failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        DiaryEvents.entryDeleted.append { entryId in
            guard isEnabled(in: container) else { return }
            Task { @MainActor in
                do {
                    try await writer.delete(entryId: entryId)
                } catch {
                    log.error("Meal delete failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        DiaryEvents.weightChanged.append {
            guard isEnabled(in: container) else { return }
            Task { @MainActor in await sync.refresh() }
        }
    }
}
