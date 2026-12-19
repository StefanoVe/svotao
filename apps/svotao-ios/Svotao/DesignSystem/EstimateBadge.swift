import SwiftUI

struct EstimateBadge: View {
    enum Style {
        case full
        case compact
    }

    let style: Style

    init(style: Style = .full) {
        self.style = style
    }

    var body: some View {
        switch style {
        case .full:
            Label("Stima", systemImage: "questionmark.diamond")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color("Warning"))
                .accessibilityIdentifier("badge.estimate")
        case .compact:
            Image(systemName: "questionmark.diamond")
                .foregroundStyle(Color("Warning"))
                .accessibilityLabel("Stima: valori stimati da Claude")
                .accessibilityIdentifier("badge.estimate")
        }
    }
}
