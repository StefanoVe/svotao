import SwiftData
import SwiftUI

@main
struct SvotaoApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try PersistenceController.makeShared()
        } catch {
            // The store could not be opened: fail loudly rather than lose data silently.
            fatalError("Svotao store could not be opened: \(error)")
        }
        // Must run before launch finishes: BGTaskScheduler registration fails if done later.
        startFeatures()
    }

    @MainActor private func startFeatures() {
        HealthBootstrap.start(container: container)
        SuggestionsBootstrap.start(container: container)
        RemindersBootstrap.start(container: container)
        // After a backup import the habit cache is rebuilt (DataPortabilityView posts this).
        let container = container
        NotificationCenter.default.addObserver(
            forName: Notification.Name("SvotaoHabitsNeedRebuild"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { try? HabitCache.rebuild(context: container.mainContext) }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
