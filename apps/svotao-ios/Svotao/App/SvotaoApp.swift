import NutritionCore
import SwiftData
import SwiftUI

@main
struct SvotaoApp: App {
    let container: ModelContainer

    init() {
        #if DEBUG
        // UI tests: a fresh in-memory store with a profile, so onboarding does not cover the screen.
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            container = PersistenceController.makeInMemory()
            Self.seedUITestProfile(in: container)
            // The water toggle lives in the App Group defaults, which survive between runs on the simulator. A
            // value left at "off" would hide the breakdown's water row, so every UI-test launch starts with it on.
            UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
                .set(true, forKey: AppDependencies.waterTrackerEnabledKey)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-uiTestingDiarySeed") {
                seedDiaryUITestData(context: container.mainContext)
            }
            #endif
            return
        }
        #endif
        do {
            container = try PersistenceController.makeShared()
        } catch {
            // The store could not be opened: fail loudly rather than lose data silently.
            fatalError("Svotao store could not be opened: \(error)")
        }
        // Must run before launch finishes: BGTaskScheduler registration fails if done later.
        startFeatures()
        backfillLastUsedAtOnce()
    }

    /// Fills `Food.lastUsedAt` from existing entries, once (spec 002 R4). Errors are ignored:
    /// the flag stays unset, so the next launch retries.
    @MainActor private func backfillLastUsedAtOnce() {
        let key = "backfill.lastUsedAt.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        do {
            try FoodRepository(context: container.mainContext).backfillLastUsedAt()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            // Not fatal: retried on the next launch.
        }
    }

    #if DEBUG
    @MainActor private static func seedUITestProfile(in container: ModelContainer) {
        let context = container.mainContext
        context.insert(Profile(
            sex: "female", birthDate: Calendar.current.date(byAdding: .year, value: -30, to: .now)!,
            heightCm: 170, activityLevel: "moderate", goal: "maintain", weeklyRateKg: 0))
        try? TargetRepository(context: context).logWeight(kg: 65)
        context.insert(Food(
            name: "Yogurt greco 0%", nutrients: Nutrients(kcal: 59, fat: 0.4, carbs: 3.6, protein: 10),
            source: .manual))
    }
    #endif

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
