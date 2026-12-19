import Foundation
import Testing
@testable import Portability

private func fixtureData(_ name: String) throws -> Data {
    let url = try #require(
        Bundle.module.url(forResource: name, withExtension: "svotao", subdirectory: "backup"))
    return try Data(contentsOf: url)
}

private func migratedObject(_ json: String) throws -> [String: Any] {
    let migrated = try SvotaoBackupCodec.migrate(from: 1, data: Data(json.utf8))
    return try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
}

private func entries(in object: [String: Any]) throws -> [[String: Any]] {
    try #require(object["diaryEntries"] as? [[String: Any]])
}

private let minimalV1 = """
    {
      "format": "svotao-backup",
      "schemaVersion": 1,
      "exportedAt": "2026-12-16T10:00:00Z",
      "appVersion": "1.0",
      "foods": [
        { "id": "00000000-0000-4000-8000-0000000000A1", "source": "aiEstimate" },
        { "id": "00000000-0000-4000-8000-0000000000A2", "source": "manual" }
      ],
      "diaryEntries": [
        { "id": "00000000-0000-4000-8000-0000000000E1", "foodId": "00000000-0000-4000-8000-0000000000A2", "recipeId": null, "isEstimate": true },
        { "id": "00000000-0000-4000-8000-0000000000E2", "foodId": "00000000-0000-4000-8000-0000000000A1", "recipeId": null, "isEstimate": false },
        { "id": "00000000-0000-4000-8000-0000000000E3", "foodId": null, "recipeId": "00000000-0000-4000-8000-0000000000R1", "isEstimate": true },
        { "id": "00000000-0000-4000-8000-0000000000E4", "foodId": "00000000-0000-4000-8000-0000000000Z9", "recipeId": null, "isEstimate": true }
      ],
      "assistantSettings": { "id": "00000000-0000-4000-8000-0000000000S1", "freeTextEnabled": true }
    }
    """

@Test func migrateFromV1SetsSchemaVersionTwo() throws {
    let object = try migratedObject(minimalV1)

    #expect(object["schemaVersion"] as? Int == 2)
}

@Test func migrateFromV1DropsAssistantSettingsWhateverTheirContent() throws {
    let object = try migratedObject(minimalV1)

    #expect(object["assistantSettings"] == nil)
}

@Test func migrateFromV1MarksOnlyEntriesOfAIEstimateFoods() throws {
    let rows = try entries(in: migratedObject(minimalV1))

    #expect(rows.map { $0["nutritionEstimated"] as? Bool } == [false, true, false, false])
}

@Test func migrateFromV1RemovesIsEstimateFromEveryEntry() throws {
    let rows = try entries(in: migratedObject(minimalV1))

    #expect(rows.allSatisfy { $0["isEstimate"] == nil })
}

@Test func legacyAssistantBackupImportsWithoutError() throws {
    let backup = try SvotaoBackupCodec.decode(try fixtureData("legacy-assistant-v1"))

    #expect(backup.schemaVersion == 2)
    #expect(backup.diaryEntries.count == 2)
}

@Test func legacyAssistantBackupMarksOnlyTheAIEstimateEntry() throws {
    let backup = try SvotaoBackupCodec.decode(try fixtureData("legacy-assistant-v1"))

    #expect(backup.diaryEntries[0].nutritionEstimated == false)
    #expect(backup.diaryEntries[1].nutritionEstimated)
}

@Test func legacyAssistantBackupPlanHasNoAssistantRecord() throws {
    let backup = try SvotaoBackupCodec.decode(try fixtureData("legacy-assistant-v1"))
    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())

    #expect(plan.counts["assistantSettings"] == nil)
    #expect(plan.skipped.isEmpty)
}

@Test func sampleV1StillImportsWithEveryRecordAndNoEstimates() throws {
    let backup = try SvotaoBackupCodec.decode(try fixtureData("sample-v1"))
    let plan = MergePlanner.plan(backup: backup, existing: ImportStoreSnapshot())

    #expect(backup.schemaVersion == 2)
    #expect(backup.diaryEntries.count == 1)
    #expect(backup.diaryEntries.allSatisfy { !$0.nutritionEstimated })
    #expect(plan.counts["diaryEntries"] == 1)
    #expect(plan.counts["foods"] == 1)
    #expect(plan.counts["assistantSettings"] == nil)
}
