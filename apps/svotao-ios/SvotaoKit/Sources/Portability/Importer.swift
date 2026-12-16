import Foundation

/// What the merge needs to know about the existing store. The app implements it over SwiftData
/// (or uses `ImportStoreSnapshot`).
public protocol ImportStore {
    var targetSetIds: Set<UUID> { get }
    var foodIds: Set<UUID> { get }
    var recipeIds: Set<UUID> { get }
    var diaryEntryIds: Set<UUID> { get }
    var waterLogIds: Set<UUID> { get }
    var weightLogIds: Set<UUID> { get }
    var recurringMealIds: Set<UUID> { get }
    /// Barcode → id of the existing food that has it.
    var foodIdByBarcode: [String: UUID] { get }
    /// Singletons: a profile, reminder settings or assistant settings already exist in the store.
    var hasProfile: Bool { get }
    var hasReminderSettings: Bool { get }
    var hasAssistantSettings: Bool { get }
}

/// A plain value implementation of `ImportStore`, useful for tests and for building a snapshot.
public struct ImportStoreSnapshot: ImportStore, Sendable {
    public var targetSetIds: Set<UUID>
    public var foodIds: Set<UUID>
    public var recipeIds: Set<UUID>
    public var diaryEntryIds: Set<UUID>
    public var waterLogIds: Set<UUID>
    public var weightLogIds: Set<UUID>
    public var recurringMealIds: Set<UUID>
    public var foodIdByBarcode: [String: UUID]
    public var hasProfile: Bool
    public var hasReminderSettings: Bool
    public var hasAssistantSettings: Bool

    public init(
        targetSetIds: Set<UUID> = [], foodIds: Set<UUID> = [], recipeIds: Set<UUID> = [],
        diaryEntryIds: Set<UUID> = [], waterLogIds: Set<UUID> = [], weightLogIds: Set<UUID> = [],
        recurringMealIds: Set<UUID> = [], foodIdByBarcode: [String: UUID] = [:],
        hasProfile: Bool = false, hasReminderSettings: Bool = false,
        hasAssistantSettings: Bool = false
    ) {
        self.targetSetIds = targetSetIds
        self.foodIds = foodIds
        self.recipeIds = recipeIds
        self.diaryEntryIds = diaryEntryIds
        self.waterLogIds = waterLogIds
        self.weightLogIds = weightLogIds
        self.recurringMealIds = recurringMealIds
        self.foodIdByBarcode = foodIdByBarcode
        self.hasProfile = hasProfile
        self.hasReminderSettings = hasReminderSettings
        self.hasAssistantSettings = hasAssistantSettings
    }
}

/// The result of previewing one import file. Nothing is written until the app commits `plan`.
public struct ImportPreview: Equatable, Sendable {
    public var fileName: String
    public var plan: MergePlan

    public init(fileName: String, plan: MergePlan) {
        self.fileName = fileName
        self.plan = plan
    }
}

/// An import source (research R10). Each source plugs in here and needs no other change.
public protocol Importer {
    static func canImport(_ file: URL) -> Bool
    /// Reads and plans the file. Writes nothing.
    func preview(_ file: URL) throws -> ImportPreview
}

/// Importer for the `.svotao` backup. It is built over the store it merges into.
public struct SvotaoBackupImporter: Importer {
    public let store: any ImportStore

    public init(store: any ImportStore) {
        self.store = store
    }

    public static func canImport(_ file: URL) -> Bool {
        file.pathExtension.lowercased() == "svotao"
    }

    public func preview(_ file: URL) throws -> ImportPreview {
        let data = try Data(contentsOf: file)
        let backup = try SvotaoBackupCodec.decode(data)
        let plan = MergePlanner.plan(backup: backup, existing: store)
        return ImportPreview(fileName: file.lastPathComponent, plan: plan)
    }
}
