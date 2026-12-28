import Foundation

enum StoreRelocator {
    static func copyStoreIfNeeded(from legacy: URL, to shared: URL, fileManager: FileManager = .default) throws {
        guard !fileManager.fileExists(atPath: shared.path), fileManager.fileExists(atPath: legacy.path) else { return }
        try fileManager.createDirectory(at: shared.deletingLastPathComponent(), withIntermediateDirectories: true)

        for (source, destination) in companionFiles(legacy: legacy, shared: shared) {
            try? fileManager.removeItem(at: destination)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.copyItem(at: source, to: destination)
            }
        }

        let temporary = shared.deletingLastPathComponent()
            .appendingPathComponent(shared.lastPathComponent + ".copying")
        try? fileManager.removeItem(at: temporary)
        try fileManager.copyItem(at: legacy, to: temporary)
        try fileManager.moveItem(at: temporary, to: shared)
    }

    static func copyDefaultsOnce(from legacy: [String: Any], to shared: UserDefaults) {
        let flag = "migration.appGroupDefaults.v1"
        guard !shared.bool(forKey: flag) else { return }
        for (key, value) in legacy where shared.object(forKey: key) == nil {
            shared.set(value, forKey: key)
        }
        shared.set(true, forKey: flag)
    }

    private static func companionFiles(legacy: URL, shared: URL) -> [(source: URL, destination: URL)] {
        let legacyFolder = legacy.deletingLastPathComponent()
        let sharedFolder = shared.deletingLastPathComponent()
        let supportName = "." + legacy.deletingPathExtension().lastPathComponent + "_SUPPORT"
        return [
            (
                legacyFolder.appendingPathComponent(legacy.lastPathComponent + "-wal"),
                sharedFolder.appendingPathComponent(shared.lastPathComponent + "-wal")
            ),
            (
                legacyFolder.appendingPathComponent(supportName, isDirectory: true),
                sharedFolder.appendingPathComponent(supportName, isDirectory: true)
            ),
        ]
    }
}
