import Foundation
import MealAssistant
import Security
import Testing
@testable import Svotao

@Suite(.serialized)
struct BridgeCredentialStoreTests {
    private let store = BridgeCredentialStore()
    private let probe = "fake-probe-password-7731"

    init() {
        BridgeCredentialStore().delete()
    }

    @Test func savesReadsReplacesAndDeletesThePassword() throws {
        defer { store.delete() }

        try store.save("fake-first-password")
        #expect(store.password() == "fake-first-password")
        #expect(store.hasPassword)

        try store.save("fake-second-password")
        #expect(store.password() == "fake-second-password")

        store.delete()
        #expect(store.password() == nil)
        #expect(!store.hasPassword)
    }

    @Test func passwordIsNeverWrittenToUserDefaults() throws {
        defer { store.delete() }
        try store.save(probe)

        let standard = UserDefaults.standard.dictionaryRepresentation()
        let appGroup = UserDefaults(suiteName: PersistenceController.appGroupIdentifier)?
            .dictionaryRepresentation() ?? [:]
        for dictionary in [standard, appGroup] {
            for value in dictionary.values {
                #expect(!String(describing: value).contains(probe))
            }
        }
    }

    @Test func keychainItemHasTheDeviceOnlyAttributes() throws {
        defer { store.delete() }
        try store.save(probe)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.svotao.bridge",
            kSecAttrAccount as String: "bridge-password",
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        #expect(status == errSecSuccess)

        let attributes = try #require(result as? [String: Any])
        #expect(attributes[kSecAttrService as String] as? String == "com.svotao.bridge")
        #expect(attributes[kSecAttrAccount as String] as? String == "bridge-password")
        #expect(attributes[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect((attributes[kSecAttrSynchronizable as String] as? Bool) != true)
    }
}
