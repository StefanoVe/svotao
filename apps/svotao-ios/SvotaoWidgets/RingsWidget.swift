import SwiftUI
import WidgetKit

struct RingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "rings", provider: RingsProvider()) { entry in
            RingsWidgetView(entry: entry)
        }
        .configurationDisplayName("rings.title")
        .description("rings.description")
        .supportedFamilies([.accessoryCircular])
        .contentMarginsDisabled()
    }
}
