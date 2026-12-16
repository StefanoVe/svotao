import BackgroundTasks
import Foundation
import SwiftData

/// Start-up wiring for the reminders. Must be called once from `SvotaoApp.init` (before the first
/// scene is shown, because BGTaskScheduler requires registration during launch).
enum RemindersBootstrap {
    /// The first element of `BGTaskSchedulerPermittedIdentifiers` in Info.plist.
    static let taskIdentifier: String = {
        let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        return identifiers?.first ?? "com.svotao.svotao.reminders"
    }()

    @MainActor private static var started = false

    @MainActor
    static func start(container: ModelContainer) {
        guard !started else { return }
        started = true

        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            let box = RefreshTaskBox(task: task)
            Task { @MainActor in
                let scheduler = ReminderScheduler(context: container.mainContext)
                await scheduler.reschedule()
                await scheduleRefresh()
                box.task.setTaskCompleted(success: true)
            }
        }

        // A logged meal cancels that slot's reminder for today; the plan is rebuilt afterwards.
        DiaryEvents.entryChanged.append { entry, _ in
            if Calendar.current.isDateInToday(entry.day) {
                ReminderScheduler.cancelToday(slot: entry.mealSlot)
            }
            Task { @MainActor in
                await ReminderScheduler(context: container.mainContext).reschedule()
            }
        }
        DiaryEvents.waterChanged.append {
            Task { @MainActor in
                await ReminderScheduler(context: container.mainContext).reschedule()
            }
        }
        DiaryEvents.weightChanged.append {
            Task { @MainActor in
                await ReminderScheduler(context: container.mainContext).reschedule()
            }
        }

        Task { @MainActor in
            await scheduleRefresh()
            await ReminderScheduler(context: container.mainContext).reschedule()
        }
    }

    /// Asks iOS for the next background refresh, no earlier than 4 hours from now.
    static func scheduleRefresh() async {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 60 * 60)
        try? await BGTaskScheduler.shared.submitTaskRequest(request)
    }
}

/// Carries the non-Sendable BG task into the main-actor task that completes it.
private struct RefreshTaskBox: @unchecked Sendable {
    let task: BGTask
}
