import NutritionCore
import SwiftUI
import WidgetKit

struct RingsWidgetView: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.redactionReasons) private var redactionReasons
    let entry: SvotaoEntry

    private static let sampleFills: [RingFill] = [.partial(0.5), .partial(0.25), .partial(0.75), .full]
    private static let emptyFills = Array(repeating: RingFill.empty, count: WidgetRings.slots.count)

    var body: some View {
        content
            .aspectRatio(1, contentMode: .fit)
            .widgetAccentable()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .widgetURL(SvotaoLink.today)
            .containerBackground(.clear, for: .widget)
    }

    private var presentation: Presentation {
        guard redactionReasons.isEmpty else { return .hidden }
        guard let snapshot = entry.snapshot, snapshot.hasProfile else {
            return entry.isGalleryPreview ? .sample : .unavailable
        }
        return .rings(snapshot.summary)
    }

    @ViewBuilder
    private var content: some View {
        switch presentation {
        case .hidden, .unavailable: placeholder
        case .sample: rings(Self.sampleFills, caption: "1000")
        case .rings(let summary):
            rings(fills(for: summary), caption: WidgetRings.calorieCaption(for: summary.kcal))
        }
    }

    private var spokenLabel: String {
        switch presentation {
        case .hidden: String(localized: "rings.spoken.hidden")
        case .unavailable: String(localized: "rings.spoken.unavailable")
        case .sample: String(localized: "rings.spoken.sample")
        case .rings(let summary): spokenSentences(for: summary)
        }
    }

    private var trackColour: Color {
        Color(white: isLuminanceReduced ? 0.3 : 0.35)
    }

    private func fills(for summary: DaySummary) -> [RingFill] {
        WidgetRings.slots.map { $0.fill(for: summary.progress(for: $0.goal)) }
    }

    private func rings(_ fills: [RingFill], caption: String?) -> some View {
        ZStack {
            ForEach(WidgetRings.slots.indices, id: \.self) { index in
                RingSlotView(
                    slot: WidgetRings.slots[index],
                    fill: fills[index],
                    trackColour: trackColour)
            }
            if let caption {
                RingsCaption(text: caption)
            }
        }
        .privacySensitive()
    }

    private var placeholder: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width, proxy.size.height) / CGFloat(WidgetRings.side)
            ZStack {
                rings(Self.emptyFills, caption: nil)
                Image(systemName: "fork.knife")
                    .font(.system(size: 10.5 * scale))
                    .foregroundStyle(.primary)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .unredacted()
    }

    private func spokenSentences(for summary: DaySummary) -> String {
        WidgetRings.slots
            .map { spokenSentence(for: summary.progress(for: $0.goal)) }
            .joined(separator: " ")
    }

    private func spokenSentence(for progress: MacroProgress) -> String {
        let eaten = Int(progress.eaten.rounded())
        guard let target = progress.target else {
            return noTargetSentence(progress.goal, eaten: eaten)
        }
        return targetSentence(progress.goal, eaten: eaten, target: Int(target.rounded()))
    }

    private func noTargetSentence(_ goal: NutrientGoal, eaten: Int) -> String {
        switch goal {
        case .kcal: String(localized: "rings.spoken.kcal.noTarget \(eaten)")
        case .protein: String(localized: "rings.spoken.protein.noTarget \(eaten)")
        case .carbs: String(localized: "rings.spoken.carbs.noTarget \(eaten)")
        case .fat: String(localized: "rings.spoken.fat.noTarget \(eaten)")
        }
    }

    private func targetSentence(_ goal: NutrientGoal, eaten: Int, target: Int) -> String {
        switch goal {
        case .kcal: String(localized: "rings.spoken.kcal \(eaten) \(target)")
        case .protein: String(localized: "rings.spoken.protein \(eaten) \(target)")
        case .carbs: String(localized: "rings.spoken.carbs \(eaten) \(target)")
        case .fat: String(localized: "rings.spoken.fat \(eaten) \(target)")
        }
    }

    private enum Presentation {
        case hidden
        case unavailable
        case sample
        case rings(DaySummary)
    }
}

private struct RingSlotView: View {
    let slot: RingSlot
    let fill: RingFill
    let trackColour: Color

    var body: some View {
        ZStack {
            if !isLapped {
                RingArc(centreRadius: slot.centreRadius, width: slot.width)
                    .fill(trackColour)
            }
            progress
        }
    }

    private var isLapped: Bool {
        if case .lapped = fill { return true }
        return false
    }

    @ViewBuilder
    private var progress: some View {
        switch fill {
        case .empty: EmptyView()
        case .partial(let share): arc(share: share)
        case .full: arc(share: 1)
        case .lapped(let excess):
            RingArc(
                centreRadius: slot.centreRadius,
                width: slot.width,
                grooveWidth: slot.grooveWidth,
                grooveShare: excess)
                .fill(Color.primary)
        }
    }

    private func arc(share: Double) -> some View {
        RingArc(centreRadius: slot.centreRadius, width: slot.width, share: share)
            .fill(Color.primary)
    }
}

private struct RingsCaption: View {
    let text: String

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width, proxy.size.height) / CGFloat(WidgetRings.side)
            Text(verbatim: text)
                .font(.system(size: 11 * scale, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.primary)
                .frame(width: 29 * scale, height: 13 * scale)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + 22.5 * scale)
        }
    }
}
