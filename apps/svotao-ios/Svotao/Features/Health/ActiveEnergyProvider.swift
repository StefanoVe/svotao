import HealthKit
import SwiftData
import SwiftUI

@MainActor
final class ActiveEnergyProvider {
    private let context: ModelContext
    private let health: HealthService

    init(context: ModelContext, health: HealthService = .shared) {
        self.context = context
        self.health = health
    }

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
