import SwiftUI

struct AssistantModeHeader: View {
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "text.bubble.fill")
                .font(.title3)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Chiedi a Claude")
                    .font(.headline)
                Text("Scrivi cosa hai mangiato e premi Invia.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            closeButton
        }
        .padding(14)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .accessibilityLabel("Esci da Chiedi a Claude")
        .accessibilityIdentifier("assistant.mode.close")
    }
}

#Preview("Chiedi a Claude") {
    VStack {
        AssistantModeHeader {}
        Spacer()
    }
    .padding(.top, 16)
}

#Preview("Chiedi a Claude, testo grande") {
    VStack {
        AssistantModeHeader {}
        Spacer()
    }
    .padding(.top, 16)
    .environment(\.dynamicTypeSize, .accessibility3)
}
