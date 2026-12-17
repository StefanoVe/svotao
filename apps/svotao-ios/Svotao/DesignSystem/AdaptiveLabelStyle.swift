import SwiftUI

/// Icon only below accessibility text sizes; icon and title at `.accessibility1` and larger.
/// The title stays the accessibility label in both cases, so VoiceOver always reads the action name.
struct AdaptiveLabelStyle: LabelStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if dynamicTypeSize >= .accessibility1 {
            HStack(spacing: 6) {
                configuration.icon
                configuration.title
            }
        } else {
            configuration.icon
                .accessibilityRepresentation {
                    configuration.title
                }
        }
    }
}
