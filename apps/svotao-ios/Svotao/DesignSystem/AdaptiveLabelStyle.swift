import SwiftUI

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
