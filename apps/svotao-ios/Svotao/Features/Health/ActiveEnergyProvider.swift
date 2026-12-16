import HealthKit
import SwiftData
import SwiftUI

/// Active energy burned on a day, read from Health (FR-033). It is returned only when
/// `Profile.useActiveEnergy` is on, so it stays off by default.
@MainActor
final class ActiveEnergyProvider {
    private let context: ModelContext
    private let health: HealthService

    init(context: ModelContext, health: HealthService = .shared) {
        self.context = context
        self.health = health
    }

    /// Cumulative active kcal for the local calendar day. Returns 0 when the setting is off, when
    /// Health is not enabled, or when the read fails or is denied (FR-035).
    func activeKcal(on day: Date) async -> Double {
        guard let profile = try? TargetRepository(context: context).profile(),
              profile.useActiveEnergy, profile.healthKitEnabled, health.isAvailable
        else { return 0 }

        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        let predicate = HKSamplePredicate.quantitySample(
            type: HealthTypes.activeEnergy,
            predicate: HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate))
        let descriptor = HKStatisticsQueryDescriptor(predicate: predicate, options: .cumulativeSum)
        do {
            let statistics = try await descriptor.result(for: health.store)
            return statistics?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
        } catch {
            return 0
        }
    }
}

/// Loads the active energy of `day` and passes it to `content`, for `DayHeaderView(activeEnergyKcal:)`.
/// Reloads when the day changes. Shows the budget without active energy until the value arrives.
///
/// Usage in DiaryDayView:
/// `ActiveEnergyLoader(day: day) { kcal in DayHeaderView(day: day, eaten: ..., target: target, activeEnergyKcal: kcal) }`
struct ActiveEnergyLoader<Content: View>: View {
    let day: Date
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.modelContext) private var context
    @State private var kcal: Double = 0

    var body: some View {
        content(kcal)
            .task(id: day) {
                kcal = await ActiveEnergyProvider(context: context).activeKcal(on: day)
            }
    }
}
