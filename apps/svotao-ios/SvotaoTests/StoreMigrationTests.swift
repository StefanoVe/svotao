import Foundation
import SwiftData
import Testing
@testable import Svotao

private struct ExpectedEntry: Decodable {
    let id: UUID
    let quantity: Double
    let unit: String
    let kcal: Double
    let isEstimate: Bool
    let origin: String
}

private struct ExpectedStore: Decodable {
    let profileCount: Int
    let foodCount: Int
    let entryCount: Int
    let entries: [ExpectedEntry]
    let assistantSettingsCount: Int
}

private let fixtureDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Fixtures/store-0.1.9", isDirectory: true)

private func copyFixtureStore() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for name in ["svotao.store", "svotao.store-wal", "svotao.store-shm"] {
        try FileManager.default.copyItem(
            at: fixtureDirectory.appendingPathComponent(name),
            to: directory.appendingPathComponent(name))
    }
    return directory.appendingPathComponent("svotao.store")
}

private func openMigratedStore() throws -> ModelContainer {
    let storeURL = try copyFixtureStore()
    return try ModelContainer(
        for: Schema(SvotaoSchema.models), configurations: ModelConfiguration(url: storeURL))
}

private func loadExpected() throws -> ExpectedStore {
    let data = try Data(contentsOf: fixtureDirectory.appendingPathComponent("expected.json"))
    return try JSONDecoder().decode(ExpectedStore.self, from: data)
}

@MainActor
@Test func storeFromVersion0190OpensWithTheNewSchema() throws {
    let container = try openMigratedStore()
    let context = ModelContext(container)
    let expected = try loadExpected()
    #expect(try context.fetchCount(FetchDescriptor<DiaryEntry>()) == expected.entryCount)
}

@MainActor
@Test func everyEntryKeepsItsValuesAfterMigration() throws {
    let container = try openMigratedStore()
    let context = ModelContext(container)
    let expected = try loadExpected()
    let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
    let entriesByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
    #expect(entries.count == expected.entryCount)
    for record in expected.entries {
        let entry = try #require(entriesByID[record.id])
        #expect(entry.quantity == record.quantity)
        #expect(entry.unitRaw == record.unit)
        #expect(entry.nutrientsSnapshot.kcal == record.kcal)
        #expect(entry.originRaw == record.origin)
    }
}

@MainActor
@Test func estimateMarkIsFalseOnEveryMigratedEntry() throws {
    let container = try openMigratedStore()
    let entries = try ModelContext(container).fetch(FetchDescriptor<DiaryEntry>())
    #expect(!entries.isEmpty)
    #expect(entries.allSatisfy { $0.nutritionEstimated == false })
}

@MainActor
@Test func assistantSettingsEntityIsGoneWithoutError() throws {
    let container = try openMigratedStore()
    #expect(SvotaoSchema.models.count == 12)
    #expect(try ModelContext(container).fetchCount(FetchDescriptor<DiaryEntry>()) == (try loadExpected()).entryCount)
}

@MainActor
@Test func freeTextEntryStaysReadableAndEditable() throws {
    let container = try openMigratedStore()
    let context = ModelContext(container)
    let freeText = try #require(
        try context.fetch(FetchDescriptor<DiaryEntry>()).first { $0.originRaw == EntryOrigin.freeText.rawValue })
    #expect(freeText.origin == .freeText)
    freeText.quantity = 2
    try context.save()
    let reloaded = try #require(
        try ModelContext(container).fetch(FetchDescriptor<DiaryEntry>()).first { $0.origin == .freeText })
    #expect(reloaded.quantity == 2)
}
