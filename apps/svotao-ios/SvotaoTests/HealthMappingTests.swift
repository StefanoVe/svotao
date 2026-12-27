import Foundation
import HealthKit
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

struct HealthMealPlanCase: CustomTestStringConvertible, Sendable {
    let label: String
    let nutrients: Nutrients
    let energy: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    var testDescription: String { label }
}

struct WeightSampleSpec: Sendable {
    let minute: Int
    let kg: Double
    let isOwn: Bool
}

struct WeightImportUpsertCase: CustomTestStringConvertible, Sendable {
    let label: String
    let samples: [WeightSampleSpec]
    let hiddenDay: Bool
    let expectedKg: [Double]

    var testDescription: String { label }
}

struct WeightImportRemovalCase: CustomTestStringConvertible, Sendable {
    let label: String
    let includesStale: Bool

    var testDescription: String { label }
}

enum WeightWriteScenario: Sendable {
    case saveNewOnly
    case repeatRun
    case replacedOnly
}

struct WeightWriteCase: CustomTestStringConvertible, Sendable {
    let label: String
    let scenario: WeightWriteScenario

    var testDescription: String { label }
}

private let mealPlanCases: [HealthMealPlanCase] = [
    HealthMealPlanCase(
        label: "positive values map to the four dietary samples", nutrients: Nutrients(kcal: 412, fat: 14, carbs: 52, protein: 21),
        energy: 412, protein: 21, carbs: 52, fat: 14),
    HealthMealPlanCase(
        label: "negative values are clamped to zero", nutrients: Nutrients(kcal: -1, fat: -2, carbs: 0, protein: 3),
        energy: 0, protein: 3, carbs: 0, fat: 0),
]

private let weightUpsertCases: [WeightImportUpsertCase] = [
    WeightImportUpsertCase(label: "samples of Svotao itself are skipped", samples: [WeightSampleSpec(minute: 0, kg: 80, isOwn: true), WeightSampleSpec(minute: 5, kg: 79.5, isOwn: false)], hiddenDay: false, expectedKg: [79.5]),
    WeightImportUpsertCase(label: "a day that already has a Svotao weight is hidden", samples: [WeightSampleSpec(minute: 0, kg: 80, isOwn: false)], hiddenDay: true, expectedKg: []),
    WeightImportUpsertCase(label: "one sample per day, the latest", samples: [WeightSampleSpec(minute: 0, kg: 80, isOwn: false), WeightSampleSpec(minute: 90, kg: 79.2, isOwn: false)], hiddenDay: false, expectedKg: [79.2]),
    WeightImportUpsertCase(label: "weights outside the range are ignored", samples: [WeightSampleSpec(minute: 0, kg: 5, isOwn: false)], hiddenDay: false, expectedKg: []),
]

private let weightRemovalCases: [WeightImportRemovalCase] = [
    WeightImportRemovalCase(label: "superseded and now hidden rows are removed", includesStale: true),
    WeightImportRemovalCase(label: "a rerun removes nothing", includesStale: false),
]

private let weightWriteCases: [WeightWriteCase] = [
    WeightWriteCase(label: "saves only weights not yet in health", scenario: .saveNewOnly),
    WeightWriteCase(label: "a repeat is idempotent", scenario: .repeatRun),
    WeightWriteCase(label: "removes samples of replaced weights only", scenario: .replacedOnly),
]

@MainActor
struct HealthMappingTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func date(_ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 1
        parts.day = day
        parts.hour = hour
        parts.minute = minute
        return utc.date(from: parts) ?? .distantPast
    }

    private func value(_ plan: HealthMapping.MealPlan, _ kind: HealthMapping.NutrientKind) -> Double? {
        plan.value(for: kind)
    }

    private func sample(_ minute: Int, day: Int, kg: Double, own: Bool = false) -> HealthMapping.HealthWeightSample {
        HealthMapping.HealthWeightSample(
            uuid: UUID(), measuredAt: date(day, hour: 7, minute: minute), kg: kg, isOwnSource: own)
    }

    @Test(arguments: mealPlanCases)
    func mealPlanMapsDietarySamplesWithSyncIdentity(_ scenario: HealthMealPlanCase) {
        let id = UUID()
        let loggedAt = date(10, hour: 13, minute: 30)

        let plan = HealthMapping.mealPlan(entryId: id, syncVersion: 1, nutrients: scenario.nutrients, loggedAt: loggedAt)

        #expect(plan.syncIdentifier == "svotao-entry-\(id.uuidString)")
        #expect(plan.syncVersion == 1)
        #expect(plan.date == loggedAt)
        #expect(plan.samples.count == 4)
        #expect(value(plan, .energy) == scenario.energy)
        #expect(value(plan, .protein) == scenario.protein)
        #expect(value(plan, .carbs) == scenario.carbs)
        #expect(value(plan, .fat) == scenario.fat)
    }

    @Test func mealSyncIdentifierIsStableAcrossVersions() {
        let id = UUID()
        let first = HealthMapping.mealPlan(entryId: id, syncVersion: 1, nutrients: Nutrients(kcal: 1, fat: 0, carbs: 0, protein: 0), loggedAt: date(10))
        let second = HealthMapping.mealPlan(entryId: id, syncVersion: 2, nutrients: Nutrients(kcal: 2, fat: 0, carbs: 0, protein: 0), loggedAt: date(10))

        #expect(first.syncIdentifier == second.syncIdentifier)
        #expect(second.syncVersion > first.syncVersion)
    }

    @Test func syncVersionIncreasesWhenEntryIsEdited() throws {
        let container = PersistenceController.makeInMemory()
        let context = ModelContext(container)
        let repo = DiaryRepository(context: context)
        let food = Food(name: "Riso", nutrients: Nutrients(kcal: 130, fat: 0.3, carbs: 28, protein: 2.7), source: .manual)
        context.insert(food)
        let day = Day.start(of: date(10), calendar: utc)

        let entry = try repo.log(food: food, quantity: 100, unit: .g, slot: .lunch, day: day, origin: .manual)
        let created = HealthMapping.mealPlan(
            entryId: entry.id, syncVersion: entry.healthKitSyncVersion,
            nutrients: entry.nutrientsSnapshot, loggedAt: entry.loggedAt)
        #expect(created.syncVersion == 1)

        try repo.update(entry, quantity: 200, unit: .g, servingLabel: nil, slot: .lunch, day: day)
        let edited = HealthMapping.mealPlan(
            entryId: entry.id, syncVersion: entry.healthKitSyncVersion,
            nutrients: entry.nutrientsSnapshot, loggedAt: entry.loggedAt)

        #expect(edited.syncVersion == 2)
        #expect(edited.syncVersion > created.syncVersion)
        #expect(edited.syncIdentifier == created.syncIdentifier)
        #expect(value(edited, .energy) == 260)
    }

    @Test(arguments: weightUpsertCases)
    func weightImportUpsertsOnlyExternalLatestSamplesOnFreeDays(_ scenario: WeightImportUpsertCase) {
        let samples = scenario.samples.map { spec in
            sample(spec.minute, day: 10, kg: spec.kg, own: spec.isOwn)
        }
        let svotaoDays: Set<Date> = scenario.hiddenDay ? [Day.start(of: date(10), calendar: utc)] : []

        let plan = HealthMapping.weightImportPlan(
            samples: samples, svotaoDays: svotaoDays, existingHealthRows: [], calendar: utc)

        #expect(plan.upserts.map(\.kg) == scenario.expectedKg)
        #expect(plan.removeUUIDs.isEmpty)
    }

    @Test(arguments: weightRemovalCases)
    func weightImportRemovesOnlyRowsNoLongerImported(_ scenario: WeightImportRemovalCase) {
        let kept = sample(0, day: 10, kg: 80)
        let superseded = UUID()
        let hiddenByDiary = UUID()
        let hiddenDay = Day.start(of: date(12), calendar: utc)
        var existing: [(uuid: UUID, day: Date)] = [(uuid: kept.uuid, day: Day.start(of: date(10), calendar: utc))]
        if scenario.includesStale {
            existing.append((uuid: superseded, day: Day.start(of: date(11), calendar: utc)))
            existing.append((uuid: hiddenByDiary, day: hiddenDay))
        }

        let plan = HealthMapping.weightImportPlan(
            samples: [kept],
            svotaoDays: scenario.includesStale ? [hiddenDay] : [] as Set<Date>,
            existingHealthRows: existing,
            calendar: utc)

        #expect(plan.upserts.map(\.uuid) == [kept.uuid])
        #expect(plan.removeUUIDs == (scenario.includesStale ? [superseded, hiddenByDiary] : []))
    }

    @Test func authorizationRequestsOnlyQuantityTypesNotCorrelations() {
        let nutrientTypes = HealthMapping.NutrientKind.allCases.map { HealthMealWriter.quantityType(for: $0) }

        #expect(!HealthTypes.shareTypes.contains { $0 is HKCorrelationType })
        #expect(!HealthTypes.readTypes.contains { $0 is HKCorrelationType })
        #expect(nutrientTypes.allSatisfy { HealthTypes.shareTypes.contains($0) })
        #expect(HealthTypes.shareTypes.contains(HealthTypes.bodyMass))
    }

    @Test(arguments: weightWriteCases)
    func weightWriteSavesNewWeightsAndRemovesOnlyReplacedSamples(_ scenario: WeightWriteCase) {
        let first = HealthMapping.SvotaoWeight(id: UUID(), kg: 80, measuredAt: date(10))
        let second = HealthMapping.SvotaoWeight(id: UUID(), kg: 79, measuredAt: date(11))
        let replacedId = UUID()
        let stale = HealthMapping.weightSyncIdentifier(weightId: replacedId)
        let foreign = "someone-else-1"

        let plan: HealthMapping.WeightWritePlan
        switch scenario.scenario {
        case .saveNewOnly:
            plan = HealthMapping.weightWritePlan(
                weights: [first, second],
                existingSyncIdentifiers: [HealthMapping.weightSyncIdentifier(weightId: first.id)])
            #expect(plan.toSave == [second])
            #expect(plan.toDeleteSyncIdentifiers.isEmpty)
        case .repeatRun:
            plan = HealthMapping.weightWritePlan(
                weights: [first],
                existingSyncIdentifiers: [HealthMapping.weightSyncIdentifier(weightId: first.id)])
            #expect(plan.toSave.isEmpty)
            #expect(plan.toDeleteSyncIdentifiers.isEmpty)
        case .replacedOnly:
            plan = HealthMapping.weightWritePlan(
                weights: [first],
                existingSyncIdentifiers: [HealthMapping.weightSyncIdentifier(weightId: first.id), stale, foreign])
            #expect(plan.toSave.isEmpty)
            #expect(plan.toDeleteSyncIdentifiers == [stale])
        }
    }
}
