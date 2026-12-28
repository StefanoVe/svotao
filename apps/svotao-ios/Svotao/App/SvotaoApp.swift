import NutritionCore
import SwiftData
import SwiftUI

@main
struct SvotaoApp: App {
    let container: ModelContainer

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            container = PersistenceController.makeInMemory()
            Self.seedUITestProfile(in: container)
            UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
                .set(true, forKey: AppDependencies.waterTrackerEnabledKey)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-uiTestingDiarySeed") {
                seedDiaryUITestData(context: container.mainContext)
            }
            if let scenario = AssistantUITestSupport.scenarioName(from: ProcessInfo.processInfo.arguments) {
                AssistantUITestSupport.install(
                    scenarioName: scenario, into: AppDependencies.shared, context: container.mainContext)
            }
            #endif
            return
        }
        #endif
        PersistenceController.adoptSharedDefaults()
        do {
            container = try PersistenceController.makeShared()
        } catch {
            fatalError("Svotao store could not be opened: \(error)")
        }
        startFeatures()
        backfillLastUsedAtOnce()
        EstimateMarkMigration.runOnce(context: container.mainContext)
    }

    @MainActor private func backfillLastUsedAtOnce() {
        let key = "backfill.lastUsedAt.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        do {
            try FoodRepository(context: container.mainContext).backfillLastUsedAt()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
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
        let container = container
        NotificationCenter.default.addObserver(
            forName: Notification.Name("SvotaoHabitsNeedRebuild"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { try? HabitCache.rebuild(context: container.mainContext) }
        }
        WidgetRefresher.shared.startObservingSaves()
        WidgetRefresher.shared.request()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
