import SwiftUI

/// A horizontal progress bar: a faint capsule track and a colored capsule fill with a Liquid Glass layer on top,
/// like the gauge rings. `value` is the filled fraction, clamped to 0...1. It reads as a percentage to VoiceOver
/// unless the owner combines or hides it.
struct GlassProgressBar: View {
    let value: Double
    var color: Color = .accentColor
    var height: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clamped: Double { min(max(value, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * clamped
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.15))
                if clamped > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: max(width, height))
                    Color.clear
                        .frame(width: max(width, height))
                        .glassEffect(.regular.tint(color), in: Capsule())
                }
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : .snappy, value: clamped)
        .accessibilityElement()
        .accessibilityValue(Text(clamped, format: .percent.precision(.fractionLength(0))))
    }
}

#Preview("Barra") {
    VStack(spacing: 16) {
        GlassProgressBar(value: 0.3)
        GlassProgressBar(value: 0.7, color: Color("RingProtein"))
        GlassProgressBar(value: 1, color: Color("RingFat"), height: 6)
    }
    .padding()
}
