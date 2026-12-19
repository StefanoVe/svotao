import Foundation
import Testing
@testable import Portability

private func migratedObject() throws -> [String: Any] {
    let url = try #require(Bundle.module.url(forResource: "minimal-v1", withExtension: "json", subdirectory: "backup"))
    let migrated = try SvotaoBackupCodec.migrate(from: 1, data: Data(contentsOf: url))
    return try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
}

private func entries(in object: [String: Any]) throws -> [[String: Any]] {
    try #require(object["diaryEntries"] as? [[String: Any]])
}

@Test func migrateFromV1SetsVersionTwoAndDropsAssistantAndIsEstimate() throws {
    let object = try migratedObject()

    #expect(object["schemaVersion"] as? Int == 2)
    #expect(object["assistantSettings"] == nil)
    #expect(try entries(in: object).allSatisfy { $0["isEstimate"] == nil })
}

@Test func migrateFromV1MarksOnlyEntriesOfAIEstimateFoods() throws {
    let rows = try entries(in: migratedObject())

    #expect(rows.map { $0["nutritionEstimated"] as? Bool } == [false, true, false, false])
}
