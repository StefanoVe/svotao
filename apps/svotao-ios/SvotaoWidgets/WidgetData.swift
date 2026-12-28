import AppIntents
import Foundation
import NutritionCore
import SwiftData
import WidgetKit

struct SvotaoEntry: TimelineEntry, Sendable {
    let date: Date
    let snapshot: DaySnapshot?
    var isGalleryPreview = false
}

struct SvotaoConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Svotao"
    static let description = IntentDescription("Calorie di oggi e registrazione rapida.")

    init() {}
}

@MainActor
enum WidgetLoader {
    static func entries(now: Date) -> [SvotaoEntry] {
        let container = try? IntentStore.openContainer()
        let midnight = DayTimeline.nextMidnight(after: now, calendar: .current)
        return [now, midnight].map { date in
            SvotaoEntry(date: date, snapshot: snapshot(at: date, container: container))
        }
    }

    static func previewEntry(isGalleryPreview: Bool) -> SvotaoEntry {
        var entry = entries(now: .now).first ?? SvotaoEntry(date: .now, snapshot: nil)
        entry.isGalleryPreview = isGalleryPreview
        return entry
    }

    nonisolated static func timeline(entries: [SvotaoEntry], now: Date) -> Timeline<SvotaoEntry> {
        Timeline(entries: entries, policy: .after(DayTimeline.reloadDate(after: now, calendar: .current)))
    }

    private static func snapshot(at date: Date, container: ModelContainer?) -> DaySnapshot? {
        guard let container else { return nil }
        return try? DaySnapshotBuilder.build(container: container, now: date)
    }
}

struct SvotaoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SvotaoEntry {
        SvotaoEntry(date: .now, snapshot: nil)
    }

    func snapshot(for configuration: SvotaoConfigIntent, in context: Context) async -> SvotaoEntry {
        await WidgetLoader.previewEntry(isGalleryPreview: context.isPreview)
    }

    func timeline(for configuration: SvotaoConfigIntent, in context: Context) async -> Timeline<SvotaoEntry> {
        let now = Date.now
        let entries = await WidgetLoader.entries(now: now)
        return WidgetLoader.timeline(entries: entries, now: now)
    }
}

func kcalProgress(_ snapshot: DaySnapshot) -> Double {
    min(snapshot.summary.kcal.ringProgress, 1)
}
