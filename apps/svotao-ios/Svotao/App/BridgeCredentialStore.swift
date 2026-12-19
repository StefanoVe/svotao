import Foundation
import MealAssistant
import Security

enum BridgeCredentialStoreError: Error, Equatable {
    case keychain(OSStatus)
}

struct BridgeCredentialStore: BridgeCredentialSource {
    static let service = "com.svotao.bridge"
    static let account = "bridge-password"

    var hasPassword: Bool {
        password() != nil
    }

    func password() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func save(_ password: String) throws(BridgeCredentialStoreError) {
        delete()
        var item = baseQuery()
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw .keychain(status)
        }
    }

    func delete() {
        SecItemDelete(baseQuery() as CFDictionary)
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
            kSecAttrSynchronizable as String: false,
        ]
    }
}
