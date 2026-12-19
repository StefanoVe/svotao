import BackgroundTasks
import Foundation
import SwiftData

enum RemindersBootstrap {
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

    static func scheduleRefresh() async {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 60 * 60)
        try? await BGTaskScheduler.shared.submitTaskRequest(request)
    }
}

private struct RefreshTaskBox: @unchecked Sendable {
    let task: BGTask
}
