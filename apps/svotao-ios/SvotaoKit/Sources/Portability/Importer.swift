import Foundation

public protocol ImportStore {
    var targetSetIds: Set<UUID> { get }
    var foodIds: Set<UUID> { get }
    var recipeIds: Set<UUID> { get }
    var diaryEntryIds: Set<UUID> { get }
    var waterLogIds: Set<UUID> { get }
    var weightLogIds: Set<UUID> { get }
    var recurringMealIds: Set<UUID> { get }
    var foodIdByBarcode: [String: UUID] { get }
    var hasProfile: Bool { get }
    var hasReminderSettings: Bool { get }
}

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

    public init(
        targetSetIds: Set<UUID> = [], foodIds: Set<UUID> = [], recipeIds: Set<UUID> = [],
        diaryEntryIds: Set<UUID> = [], waterLogIds: Set<UUID> = [], weightLogIds: Set<UUID> = [],
        recurringMealIds: Set<UUID> = [], foodIdByBarcode: [String: UUID] = [:],
        hasProfile: Bool = false, hasReminderSettings: Bool = false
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
    }
}

public struct ImportPreview: Equatable, Sendable {
    public var fileName: String
    public var plan: MergePlan

    public init(fileName: String, plan: MergePlan) {
        self.fileName = fileName
        self.plan = plan
    }
}

public protocol Importer {
    static func canImport(_ file: URL) -> Bool
    func preview(_ file: URL) throws -> ImportPreview
}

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
