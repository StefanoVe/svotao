import SwiftUI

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
        .ignoresSafeArea()
    }
}

#Preview("Sfondo") {
    DiaryHeaderBackground()
}
