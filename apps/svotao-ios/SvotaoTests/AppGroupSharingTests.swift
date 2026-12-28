import Foundation
import NutritionCore
import SwiftData
import Testing
@testable import Svotao

@MainActor
struct AppGroupSharingTests {
    @Test func resolverPicksConfiguredOrSuffixedGroupWithContainer() {
        let configured = "group.test.svotao"
        let suffixed = "group.test.svotao.TEAM123"

        #expect(AppGroupResolver.resolve(
            configured: configured, candidates: [suffixed], hasContainer: { $0 == suffixed }) == suffixed)
        #expect(AppGroupResolver.resolve(
            configured: configured, candidates: [suffixed], hasContainer: { $0 == configured }) == configured)
        #expect(AppGroupResolver.resolve(
            configured: configured, candidates: ["group.test.app.TEAM123"],
            hasContainer: { $0 == "group.test.app.TEAM123" }) == "group.test.app.TEAM123")
        #expect(AppGroupResolver.resolve(
            configured: configured, candidates: ["group.test.app.TEAM123", suffixed],
            hasContainer: { $0 == suffixed || $0 == "group.test.app.TEAM123" }) == suffixed)
        #expect(AppGroupResolver.resolve(
            configured: configured, candidates: [suffixed], hasContainer: { _ in false }) == configured)
    }

    @Test func profileGroupsReadsEmbeddedPlistAndIgnoresGarbage() throws {
        let plist: [String: Any] = [
            "Entitlements": ["com.apple.security.application-groups": ["group.test.svotao.TEAM123"]],
        ]
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let blob = Data("junk\u{0}\u{1}".utf8) + xml + Data("\u{0}trailer".utf8)

        #expect(AppGroupResolver.profileGroups(in: blob) == ["group.test.svotao.TEAM123"])
        #expect(AppGroupResolver.profileGroups(in: Data("not a profile".utf8)) == [])
        #expect(AppGroupResolver.profileGroups(in: Data("<?xml garbage </plist>".utf8)) == [])
    }

    @Test func copyStoreIfNeededCopiesDataWithoutOverwriting() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppGroupSharingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let legacy = directory.appendingPathComponent("legacy/Svotao.store")
        let shared = directory.appendingPathComponent("shared/Library/Application Support/Svotao.store")
        try FileManager.default.createDirectory(
            at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)

        let legacyContainer = try ModelContainer(
            for: Schema(SvotaoSchema.models), configurations: ModelConfiguration(url: legacy))
        let legacyContext = ModelContext(legacyContainer)
        legacyContext.insert(Food(
            name: "Riso", nutrients: Nutrients(kcal: 130, fat: 0.3, carbs: 28, protein: 2.7), source: .manual))
        try legacyContext.save()

        try StoreRelocator.copyStoreIfNeeded(from: legacy, to: shared)

        let copied = try ModelContainer(
            for: Schema(SvotaoSchema.models), configurations: ModelConfiguration(url: shared))
        #expect(try copied.mainContext.fetchCount(FetchDescriptor<Food>()) == 1)
        #expect(FileManager.default.fileExists(atPath: legacy.path))

        legacyContext.insert(Food(
            name: "Pasta", nutrients: Nutrients(kcal: 350, fat: 1.5, carbs: 70, protein: 12), source: .manual))
        try legacyContext.save()
        try StoreRelocator.copyStoreIfNeeded(from: legacy, to: shared)

        let reopened = try ModelContainer(
            for: Schema(SvotaoSchema.models), configurations: ModelConfiguration(url: shared))
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<Food>()) == 1)
    }

    @Test func copyDefaultsOnceCopiesMissingKeysAndRunsOnce() {
        let suiteName = "svotao.tests.\(UUID().uuidString)"
        let shared = UserDefaults(suiteName: suiteName)!
        defer { shared.removePersistentDomain(forName: suiteName) }
        shared.set("keep", forKey: "existing")

        StoreRelocator.copyDefaultsOnce(from: ["existing": "legacy", "added": 3], to: shared)

        #expect(shared.string(forKey: "existing") == "keep")
        #expect(shared.integer(forKey: "added") == 3)

        StoreRelocator.copyDefaultsOnce(from: ["later": 9], to: shared)
        #expect(shared.object(forKey: "later") == nil)
    }
}
