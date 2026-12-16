import Foundation
import SwiftData

/// Creates the shared SwiftData container (research R2).
///
/// The store lives in the App Group container so the widget and App Intents can read it.
/// It is deliberately NOT excluded from backup (FR-029a): no `isExcludedFromBackup`,
/// no Caches or tmp location.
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

    /// The on-disk container used by the app and the widget.
    static func makeShared() throws -> ModelContainer {
        let config = ModelConfiguration(
            "Svotao", schema: Schema(SvotaoSchema.models), url: storeURL())
        return try ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }

    /// An in-memory container for tests and previews.
    static func makeInMemory() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        // In-memory containers cannot fail for a valid schema.
        return try! ModelContainer(for: Schema(SvotaoSchema.models), configurations: config)
    }
}
