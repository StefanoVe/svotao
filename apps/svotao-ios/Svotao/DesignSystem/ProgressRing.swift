import SwiftUI

/// A progress ring: a faint full track, the progress arc with round caps and, above 100%, a darker second lap
/// with a small shadow (R7). Extracted from the private `Ring` in `DayRings.swift`, with the same drawing.
/// The goal card, the macro tiles and the breakdown gauge use it. Its owner carries the accessibility label,
/// so the ring itself is hidden from VoiceOver. Progress changes animate unless Reduce Motion is on (FR-032).
struct ProgressRing: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.2), lineWidth: lineWidth)

            if progress > 0 {
                Circle()
                    .trim(from: 0, to: min(progress, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }

            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .brightness(-0.15)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, x: 0, y: 1)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: progress)
        .accessibilityHidden(true)
    }
}

#Preview("Anello") {
    HStack(spacing: 24) {
        ProgressRing(progress: 0.4, color: Color("RingEnergy"), lineWidth: 6)
            .frame(width: 56, height: 56)
        ProgressRing(progress: 1, color: Color("RingProtein"), lineWidth: 4)
            .frame(width: 36, height: 36)
        ProgressRing(progress: 1.5, color: Color("RingFat"), lineWidth: 4)
            .frame(width: 36, height: 36)
    }
    .padding()
}
