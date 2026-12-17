import SwiftUI

/// The 270° band of a gauge, open at the bottom, already stroked with round caps so it can be filled
/// or used as the shape of a glass effect. `progress` is the end fraction, clamped to 0...1. `from` is the start
/// fraction (default 0), so a band can cover one arc of a segmented ring.
struct GaugeBand: Shape {
    var progress: Double
    var lineWidth: CGFloat
    var from: Double = 0

    static let startDegrees: Double = 135
    static let sweepDegrees: Double = 270

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(max(progress, 0), 1)
        let start = Self.startDegrees + Self.sweepDegrees * min(max(from, 0), 1)
        let end = max(Self.startDegrees + Self.sweepDegrees * clamped, start)
        let radius = max(min(rect.width, rect.height) / 2 - lineWidth / 2, 0)
        var arc = Path()
        arc.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: radius,
            startAngle: .degrees(start),
            endAngle: .degrees(end),
            clockwise: false)
        return arc.strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round))
    }
}

/// A gauge ring open at the bottom: a faint track, the colored progress band with a Liquid Glass layer on top,
/// and an icon in the middle. Progress above 1 shows a full band. The owner carries the accessibility label.
struct GaugeRing<Icon: View>: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat
    @ViewBuilder let icon: () -> Icon

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            GaugeBand(progress: 1, lineWidth: lineWidth)
                .fill(Color.secondary.opacity(0.15))
            if progress > 0 {
                GaugeBand(progress: progress, lineWidth: lineWidth)
                    .fill(color)
                Color.clear
                    .glassEffect(.regular.tint(color), in: GaugeBand(progress: progress, lineWidth: lineWidth))
            }
            icon()
        }
        .animation(reduceMotion ? nil : .snappy, value: progress)
        .accessibilityHidden(true)
    }
}

/// The round badge in the middle of a gauge.
struct GaugeIcon: View {
    let systemName: String
    let foreground: Color
    let background: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(background, in: Circle())
    }
}

#Preview("Gauge") {
    HStack(spacing: 24) {
        GaugeRing(progress: 0.3, color: .primary, lineWidth: 12) {
            GaugeIcon(systemName: "flame.fill", foreground: Color(.systemBackground), background: .primary, size: 36)
        }
        .frame(width: 96, height: 96)
        GaugeRing(progress: 0.6, color: Color("RingProtein"), lineWidth: 8) {
            GaugeIcon(systemName: "dumbbell.fill", foreground: Color("RingProtein"), background: Color(.tertiarySystemFill), size: 24)
        }
        .frame(width: 60, height: 60)
    }
    .padding()
}
