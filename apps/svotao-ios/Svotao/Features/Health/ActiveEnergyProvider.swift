import HealthKit
import NutritionCore
import SwiftData
import SwiftUI

extension Profile {
    var countsActiveEnergy: Bool { useActiveEnergy && healthKitEnabled }
}

struct EnergyRequest: Equatable {
    let day: Date
    let activation: Int
    let isCounted: Bool
}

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
              profile.countsActiveEnergy, health.isAvailable
        else { return 0 }

        guard let kcal = await measure(on: day) else {
            return ActiveEnergyStore.read()?.kcal(on: day, calendar: .current) ?? 0
        }
        if Calendar.current.isDateInToday(day) {
            record(kcal, on: day)
        }
        return kcal
    }

    func refreshToday() async {
        _ = await activeKcal(on: Day.today())
    }

    private func measure(on day: Date) async -> Double? {
        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        let predicate = HKSamplePredicate.quantitySample(
            type: HealthTypes.activeEnergy,
            predicate: HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate))
        let descriptor = HKStatisticsQueryDescriptor(predicate: predicate, options: .cumulativeSum)
        do {
            let statistics = try await descriptor.result(for: health.store)
            return statistics?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
        } catch let error as HKError where error.code == .errorNoData {
            return 0
        } catch {
            return nil
        }
    }

    private func record(_ kcal: Double, on day: Date) {
        let reading = ActiveEnergyReading(kcal: kcal, on: day, calendar: .current)
        let previous = ActiveEnergyStore.read()
        ActiveEnergyStore.write(reading)
        let changed = previous?.dayKey != reading.dayKey || previous?.kcal.rounded() != reading.kcal.rounded()
        if changed {
            WidgetRefresher.shared.request()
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
