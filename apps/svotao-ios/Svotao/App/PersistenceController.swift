import Foundation
import SwiftData

enum PersistenceController {
    static var appGroupIdentifier: String {
        Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
            ?? "group.com.svotao.svotao"
    }

    static func storeURL() -> URL {
        let base = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier)
            ?? URL.applicationSupportDirectory
        let dir = base.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "Svotao.store")
    }

    static func makeShared() throws -> ModelContainer {
        let config = ModelConfiguration(
            "Svotao", schema: Schema(SvotaoSchema.models), url: storeURL())
        return try ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }

    static func makeInMemory() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }
}
