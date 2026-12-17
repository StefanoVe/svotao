import SwiftUI

/// The diary's background: the grouped system background, with a light accent tint that fades out
/// from the top edge (T024, R6, FR-001). The tint is left out when Reduce Transparency is on or
/// Increase Contrast is on (FR-029). The view ignores the top safe area so the tint sits behind the
/// navigation bar.
struct DiaryHeaderBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private static let tintHeight: CGFloat = 280

    private var showsTint: Bool {
        !reduceTransparency && contrast != .increased
    }

    private var tintOpacity: Double {
        colorScheme == .dark ? 0.16 : 0.10
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
            if showsTint {
                LinearGradient(
                    colors: [Color.accentColor.opacity(tintOpacity), .clear],
                    startPoint: .top,
                    endPoint: .bottom)
                    .frame(height: Self.tintHeight)
            }
        }
        .ignoresSafeArea(edges: .top)
    }
}

#Preview("Sfondo") {
    DiaryHeaderBackground()
}
