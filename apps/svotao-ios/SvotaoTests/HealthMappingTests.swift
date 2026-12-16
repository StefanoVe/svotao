import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

/// Pure mapping tests for the Health integration (T083, research R7).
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

    // MARK: Correlation from a DiaryEntry

    @Test func mealPlanCarriesFourDietarySamplesAndSyncIdentity() {
        let id = UUID()
        let nutrients = Nutrients(kcal: 412, fat: 14, carbs: 52, protein: 21)
        let loggedAt = date(10, hour: 13, minute: 30)

        let plan = HealthMapping.mealPlan(entryId: id, syncVersion: 1, nutrients: nutrients, loggedAt: loggedAt)

        #expect(plan.syncIdentifier == "svotao-entry-\(id.uuidString)")
        #expect(plan.syncVersion == 1)
        #expect(plan.date == loggedAt)
        #expect(plan.samples.count == 4)
        #expect(value(plan, .energy) == 412)
        #expect(value(plan, .protein) == 21)
        #expect(value(plan, .carbs) == 52)
        #expect(value(plan, .fat) == 14)
    }

    @Test func mealPlanClampsNegativeValuesToZero() {
        let plan = HealthMapping.mealPlan(
            entryId: UUID(), syncVersion: 1,
            nutrients: Nutrients(kcal: -1, fat: -2, carbs: 0, protein: 3), loggedAt: date(10))

        #expect(value(plan, .energy) == 0)
        #expect(value(plan, .fat) == 0)
        #expect(value(plan, .protein) == 3)
    }

    @Test func mealSyncIdentifierIsStableForAnEntry() {
        let id = UUID()
        let first = HealthMapping.mealPlan(entryId: id, syncVersion: 1, nutrients: Nutrients(kcal: 1, fat: 0, carbs: 0, protein: 0), loggedAt: date(10))
        let second = HealthMapping.mealPlan(entryId: id, syncVersion: 2, nutrients: Nutrients(kcal: 2, fat: 0, carbs: 0, protein: 0), loggedAt: date(10))

        #expect(first.syncIdentifier == second.syncIdentifier)
        #expect(second.syncVersion > first.syncVersion)
    }

    // MARK: Sync version increases on edit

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

    // MARK: Weight deduplication

    private func sample(_ minute: Int, day: Int, kg: Double, own: Bool = false) -> HealthMapping.HealthWeightSample {
        HealthMapping.HealthWeightSample(
            uuid: UUID(), measuredAt: date(day, hour: 7, minute: minute), kg: kg, isOwnSource: own)
    }

    @Test func importSkipsSvotaoOwnSamples() {
        let own = sample(0, day: 10, kg: 80, own: true)
        let external = sample(5, day: 11, kg: 79.5)

        let plan = HealthMapping.weightImportPlan(
            samples: [own, external], svotaoDays: [], existingHealthRows: [], calendar: utc)

        #expect(plan.upserts == [external])
        #expect(plan.removeUUIDs.isEmpty)
    }

    @Test func importHidesDaysThatAlreadyHaveASvotaoWeight() {
        let external = sample(0, day: 10, kg: 80)
        let svotaoDay = Day.start(of: date(10), calendar: utc)

        let plan = HealthMapping.weightImportPlan(
            samples: [external], svotaoDays: [svotaoDay], existingHealthRows: [], calendar: utc)

        #expect(plan.upserts.isEmpty)
    }

    @Test func importKeepsOneSamplePerDayTheLatestOne() {
        let early = sample(0, day: 10, kg: 80.0)
        let late = sample(90, day: 10, kg: 79.2)

        let plan = HealthMapping.weightImportPlan(
            samples: [late, early], svotaoDays: [], existingHealthRows: [], calendar: utc)

        #expect(plan.upserts == [late])
    }

    @Test func importRemovesRowsSupersededOrNowHiddenBySvotao() {
        let kept = sample(0, day: 10, kg: 80)
        let superseded = UUID()
        let hiddenByDiary = UUID()
        let hiddenDay = Day.start(of: date(12), calendar: utc)

        let plan = HealthMapping.weightImportPlan(
            samples: [kept],
            svotaoDays: [hiddenDay],
            existingHealthRows: [
                (uuid: kept.uuid, day: Day.start(of: date(10), calendar: utc)),
                (uuid: superseded, day: Day.start(of: date(11), calendar: utc)),
                (uuid: hiddenByDiary, day: hiddenDay),
            ],
            calendar: utc)

        #expect(plan.upserts.map(\.uuid) == [kept.uuid])
        #expect(plan.removeUUIDs == [superseded, hiddenByDiary])
    }

    @Test func importIgnoresOutOfRangeWeights() {
        let plan = HealthMapping.weightImportPlan(
            samples: [sample(0, day: 10, kg: 5)], svotaoDays: [], existingHealthRows: [], calendar: utc)

        #expect(plan.upserts.isEmpty)
    }

    @Test func importRunTwiceIsIdempotent() {
        let external = sample(0, day: 10, kg: 80)
        let existing = [(uuid: external.uuid, day: Day.start(of: date(10), calendar: utc))]

        let plan = HealthMapping.weightImportPlan(
            samples: [external], svotaoDays: [], existingHealthRows: existing, calendar: utc)

        #expect(plan.upserts == [external])
        #expect(plan.removeUUIDs.isEmpty)
    }

    // MARK: Weight write reconciliation

    @Test func writeSavesOnlyWeightsNotYetInHealth() {
        let first = HealthMapping.SvotaoWeight(id: UUID(), kg: 80, measuredAt: date(10))
        let second = HealthMapping.SvotaoWeight(id: UUID(), kg: 79, measuredAt: date(11))
        let existing: Set<String> = [HealthMapping.weightSyncIdentifier(weightId: first.id)]

        let plan = HealthMapping.weightWritePlan(weights: [first, second], existingSyncIdentifiers: existing)

        #expect(plan.toSave == [second])
        #expect(plan.toDeleteSyncIdentifiers.isEmpty)
    }

    @Test func writeIsIdempotentOnRepeat() {
        let weight = HealthMapping.SvotaoWeight(id: UUID(), kg: 80, measuredAt: date(10))
        let existing: Set<String> = [HealthMapping.weightSyncIdentifier(weightId: weight.id)]

        let plan = HealthMapping.weightWritePlan(weights: [weight], existingSyncIdentifiers: existing)

        #expect(plan.toSave.isEmpty)
        #expect(plan.toDeleteSyncIdentifiers.isEmpty)
    }

    @Test func writeRemovesSamplesOfReplacedWeightsOnly() {
        let current = HealthMapping.SvotaoWeight(id: UUID(), kg: 80, measuredAt: date(10))
        let replacedId = UUID()
        let stale = HealthMapping.weightSyncIdentifier(weightId: replacedId)
        let foreign = "someone-else-1"

        let plan = HealthMapping.weightWritePlan(
            weights: [current],
            existingSyncIdentifiers: [HealthMapping.weightSyncIdentifier(weightId: current.id), stale, foreign])

        #expect(plan.toSave.isEmpty)
        #expect(plan.toDeleteSyncIdentifiers == [stale])
    }
}
