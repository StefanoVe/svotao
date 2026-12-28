import WidgetKit

struct RingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> SvotaoEntry {
        SvotaoEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SvotaoEntry) -> Void) {
        let isGalleryPreview = context.isPreview
        Task { @MainActor in
            completion(WidgetLoader.previewEntry(isGalleryPreview: isGalleryPreview))
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SvotaoEntry>) -> Void) {
        Task { @MainActor in
            let now = Date.now
            completion(WidgetLoader.timeline(entries: WidgetLoader.entries(now: now), now: now))
        }
    }
}
