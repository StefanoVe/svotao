import Foundation
import SwiftData

enum StoreError: Error {
    case notShared
}

enum PersistenceController {
    static let configuredGroupIdentifier: String =
        Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
        ?? "group.com.svotao.svotao"

    static let appGroupIdentifier: String = AppGroupResolver.resolve(
        configured: configuredGroupIdentifier,
        candidates: AppGroupResolver.profileGroups(in: embeddedProfile),
        hasContainer: { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil })

    private static let isExtension = Bundle.main.bundleURL.pathExtension == "appex"

    private static var embeddedProfile: Data {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") else {
            return Data()
        }
        return (try? Data(contentsOf: url)) ?? Data()
    }

    static var legacyStoreURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Library/Application Support", directoryHint: .isDirectory)
            .appending(path: "Svotao.store")
    }

    static var sharedStoreURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appending(path: "Library/Application Support", directoryHint: .isDirectory)
            .appending(path: "Svotao.store")
    }

    static func storeURL() throws -> URL {
        if isExtension {
            guard let shared = sharedStoreURL, FileManager.default.fileExists(atPath: shared.path) else {
                throw StoreError.notShared
            }
            return shared
        }
        guard let shared = sharedStoreURL else {
            createDirectory(of: legacyStoreURL)
            return legacyStoreURL
        }
        createDirectory(of: shared)
        do {
            try StoreRelocator.copyStoreIfNeeded(from: legacyStoreURL, to: shared)
            return shared
        } catch {
            return legacyStoreURL
        }
    }

    static func adoptSharedDefaults() {
        guard appGroupIdentifier != configuredGroupIdentifier,
              let shared = UserDefaults(suiteName: appGroupIdentifier) else { return }
        let legacy = UserDefaults.standard.persistentDomain(forName: configuredGroupIdentifier) ?? [:]
        StoreRelocator.copyDefaultsOnce(from: legacy, to: shared)
    }

    static func makeShared() throws -> ModelContainer {
        let config = ModelConfiguration(
            "Svotao", schema: Schema(SvotaoSchema.models), url: try storeURL())
        return try ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }

    static func makeInMemory() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }

    private static func createDirectory(of storeURL: URL) {
        try? FileManager.default.createDirectory(
            at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    }
}
