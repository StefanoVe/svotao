import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

enum ReadingDay: Sendable {
    case noReading, yesterday, today
}

struct SnapshotCase: CustomTestStringConvertible, Sendable {
    let label: String
    let useActiveEnergy: Bool?
    let healthKitEnabled: Bool
    let reading: ReadingDay
    let targetKcal: Int?
    let nextDayTargetKcal: Int?
    let atNextMidnight: Bool
    let expectedKcalTarget: Int?
    let expectedHasProfile: Bool

    var testDescription: String { label }
}

private let snapshotCases: [SnapshotCase] = [
    SnapshotCase(
        label: "setting on adds today's active energy to the budget",
        useActiveEnergy: true, healthKitEnabled: true, reading: .today,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1900, expectedHasProfile: true),
    SnapshotCase(
        label: "setting off ignores the reading",
        useActiveEnergy: false, healthKitEnabled: true, reading: .today,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: true),
    SnapshotCase(
        label: "Health off ignores the reading",
        useActiveEnergy: true, healthKitEnabled: false, reading: .today,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: true),
    SnapshotCase(
        label: "yesterday's reading has expired",
        useActiveEnergy: true, healthKitEnabled: true, reading: .yesterday,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: true),
    SnapshotCase(
        label: "no profile ignores the reading and reports no profile",
        useActiveEnergy: nil, healthKitEnabled: true, reading: .today,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: false),
    SnapshotCase(
        label: "no reading adds nothing",
        useActiveEnergy: true, healthKitEnabled: true, reading: .noReading,
        targetKcal: 1600, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: true),
    SnapshotCase(
        label: "no target has no budget",
        useActiveEnergy: true, healthKitEnabled: true, reading: .today,
        targetKcal: nil, nextDayTargetKcal: nil, atNextMidnight: false,
        expectedKcalTarget: nil, expectedHasProfile: true),
    SnapshotCase(
        label: "before midnight the current target applies",
        useActiveEnergy: false, healthKitEnabled: false, reading: .noReading,
        targetKcal: 1600, nextDayTargetKcal: 2000, atNextMidnight: false,
        expectedKcalTarget: 1600, expectedHasProfile: true),
    SnapshotCase(
        label: "next midnight uses the new target",
        useActiveEnergy: false, healthKitEnabled: false, reading: .noReading,
        targetKcal: 1600, nextDayTargetKcal: 2000, atNextMidnight: true,
        expectedKcalTarget: 2000, expectedHasProfile: true),
]

@Suite @MainActor
struct DaySnapshotTests {
    private let container = PersistenceController.makeInMemory()

    @Test(arguments: snapshotCases)
    func snapshotUsesTheDiaryBudget(_ scenario: SnapshotCase) throws {
        let calendar = Calendar.current
        let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        let nextMidnight = Day.start(of: Day.adding(1, to: noon))
        let now = scenario.atNextMidnight ? nextMidnight : noon
        let context = container.mainContext

        if let useActiveEnergy = scenario.useActiveEnergy {
            let profile = Profile(
                sex: Sex.male.rawValue, birthDate: noon, heightCm: 180,
                activityLevel: ActivityLevel.moderate.rawValue, goal: Goal.maintain.rawValue, weeklyRateKg: 0)
            profile.useActiveEnergy = useActiveEnergy
            profile.healthKitEnabled = scenario.healthKitEnabled
            context.insert(profile)
        }
        if let kcal = scenario.targetKcal {
            context.insert(TargetSet(
                effectiveFrom: Day.start(of: noon), kcal: kcal, proteinG: 100, carbsG: 200, fatG: 50,
                source: .computed))
        }
        if let kcal = scenario.nextDayTargetKcal {
            context.insert(TargetSet(
                effectiveFrom: nextMidnight, kcal: kcal, proteinG: 100, carbsG: 200, fatG: 50,
                source: .computed))
        }
        try context.save()

        let reading: ActiveEnergyReading? = switch scenario.reading {
        case .noReading: nil
        case .yesterday: ActiveEnergyReading(kcal: 300, on: Day.adding(-1, to: noon), calendar: calendar)
        case .today: ActiveEnergyReading(kcal: 300, on: noon, calendar: calendar)
        }

        let snapshot = try DaySnapshotBuilder.build(container: container, now: now, activeEnergy: reading)

        #expect(snapshot.kcalTarget == scenario.expectedKcalTarget)
        #expect(snapshot.hasProfile == scenario.expectedHasProfile)
    }
}
