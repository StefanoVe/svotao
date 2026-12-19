import Foundation
import Portability
import SwiftData
import Testing
@testable import Svotao

@Suite(.serialized) @MainActor
struct BackupPrivacyTests {
    private let fakePassword = "fake-privacy-password-4242"
    private let fakeAddress = "https://bridge.example"
    private let credentials = BridgeCredentialStore()
    private let container = PersistenceController.makeInMemory()

    private var context: ModelContext { container.mainContext }

    private var appGroupDefaults: UserDefaults {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier) ?? .standard
    }

    init() {
        BridgeCredentialStore().delete()
        Self.clearAssistantDefaults()
    }

    private static func clearAssistantDefaults() {
        for defaults in [UserDefaults.standard, UserDefaults(suiteName: PersistenceController.appGroupIdentifier) ?? .standard] {
            defaults.removeObject(forKey: AppDependencies.assistantEnabledKey)
            defaults.removeObject(forKey: AppDependencies.bridgeAddressKey)
        }
    }

    private func configureAssistant(switchOn: Bool) throws {
        try credentials.save(fakePassword)
        appGroupDefaults.set(switchOn, forKey: AppDependencies.assistantEnabledKey)
        appGroupDefaults.set(fakeAddress, forKey: AppDependencies.bridgeAddressKey)
    }

    private func exportText() throws -> String {
        let backup = try BackupMapper.makeBackup(context: context, appVersion: "privacy-test")
        return String(decoding: try SvotaoBackupCodec.encode(backup), as: UTF8.self)
    }

    private func versionOneBackupData(withAssistantSettings: Bool) throws -> Data {
        let backup = try BackupMapper.makeBackup(context: context, appVersion: "privacy-test")
        let current = try SvotaoBackupCodec.encode(backup)
        var object = try #require(JSONSerialization.jsonObject(with: current) as? [String: Any])
        object["schemaVersion"] = 1
        if withAssistantSettings {
            object["assistantSettings"] = [
                "id": UUID().uuidString,
                "createdAt": "2026-01-01T00:00:00Z",
                "updatedAt": "2026-01-01T00:00:00Z",
                "freeTextEnabled": true,
                "diaryQuestionsEnabled": true,
            ]
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func importBackup(_ data: Data) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).svotao")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let importer = SvotaoBackupImporter(store: try BackupMapper.snapshot(context: context))
        let preview = try importer.preview(url)
        try BackupMapper.apply(preview.plan, fileName: preview.fileName, container: container)
    }

    @Test func exportNeverContainsPasswordAddressOrAssistantKeys() throws {
        defer {
            credentials.delete()
            Self.clearAssistantDefaults()
        }
        try configureAssistant(switchOn: true)

        let text = try exportText()

        #expect(!text.contains(fakePassword))
        #expect(!text.contains(fakeAddress))
        #expect(!text.contains("assistant."))
    }

    @Test func passwordIsAbsentFromOrdinaryDefaults() throws {
        defer {
            credentials.delete()
            Self.clearAssistantDefaults()
        }
        try configureAssistant(switchOn: true)

        for dictionary in [UserDefaults.standard.dictionaryRepresentation(), appGroupDefaults.dictionaryRepresentation()] {
            for value in dictionary.values {
                #expect(!String(describing: value).contains(fakePassword))
            }
        }
    }

    @Test func importLeavesAssistantSwitchAddressAndPasswordUnchangedWhenOff() throws {
        defer {
            credentials.delete()
            Self.clearAssistantDefaults()
        }
        try configureAssistant(switchOn: false)

        try importBackup(try versionOneBackupData(withAssistantSettings: true))

        #expect(!appGroupDefaults.bool(forKey: AppDependencies.assistantEnabledKey))
        #expect(appGroupDefaults.string(forKey: AppDependencies.bridgeAddressKey) == fakeAddress)
        #expect(credentials.password() == fakePassword)
    }

    @Test func importLeavesAssistantSwitchAddressAndPasswordUnchangedWhenOn() throws {
        defer {
            credentials.delete()
            Self.clearAssistantDefaults()
        }
        try configureAssistant(switchOn: true)

        try importBackup(try versionOneBackupData(withAssistantSettings: false))

        #expect(appGroupDefaults.bool(forKey: AppDependencies.assistantEnabledKey))
        #expect(appGroupDefaults.string(forKey: AppDependencies.bridgeAddressKey) == fakeAddress)
        #expect(credentials.password() == fakePassword)
    }
}
