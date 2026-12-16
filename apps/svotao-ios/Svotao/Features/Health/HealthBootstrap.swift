import Foundation
import OSLog
import SwiftData

/// Start-up wiring for Health. Call once from `SvotaoApp` (not edited by this feature):
/// `HealthBootstrap.start(container: container)`.
///
/// It always subscribes to `DiaryEvents` and starts the weight observer only when `Profile.healthKitEnabled`
/// is true. Each handler checks the flag again, so turning Health off stops the writes straight away
/// (FR-035). `HealthSettingsView` calls `start` after the user enables Health, and repeated calls are no-ops.
@MainActor
enum HealthBootstrap {
    private static let log = Logger(subsystem: "com.svotao.app", category: "Health")
    private static var started = false
    private static var observing = false
    private static var weightSync: HealthWeightSync?

    /// Whether the user has turned Health on in the profile.
    static func isEnabled(in container: ModelContainer) -> Bool {
        let context = ModelContext(container)
        guard let profile = try? TargetRepository(context: context).profile() else { return false }
        return profile.healthKitEnabled
    }

    static func start(container: ModelContainer) {
        // Subscriptions are installed once and always; each handler checks the flag, so turning
        // Health on in Settings takes effect without relaunching the app.
        if !started {
            started = true
            subscribe(container: container)
        }
        // The weight observer only starts once Health is on (Settings calls `start` again then).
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
            // Values are copied here, on the main actor, so no SwiftData object crosses into the task.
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
