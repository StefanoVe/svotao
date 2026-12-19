import FoodLookup
import SwiftUI

struct SourceBadge: View {
    let provider: ProviderID

    var body: some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
            .foregroundStyle(.secondary)
            .accessibilityLabel(accessibilityTitle)
            .accessibilityIdentifier("badge.source")
    }

    private var title: LocalizedStringKey {
        switch provider {
        case .library: "Libreria"
        case .yazio: "YAZIO"
        case .openFoodFacts: "OFF"
        }
    }

    private var accessibilityTitle: LocalizedStringKey {
        switch provider {
        case .library: "Fonte: Libreria"
        case .yazio: "Fonte: YAZIO"
        case .openFoodFacts: "Fonte: Open Food Facts"
        }
    }
}
