import SwiftUI

struct AssistantDraftEditor: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let isBusy: Bool
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            field
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("Chiedi a Claude…", text: $text, axis: .vertical)
                .lineLimit(3...4)
                .focused(isFocused)
                .accessibilityIdentifier("addFood.composer")
                .padding(.vertical, 11)
                .padding(.leading, 16)
            sendButton
        }
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var sendButton: some View {
        Button(action: submitIfPossible) {
            Image(systemName: "arrow.up")
                .font(.body.weight(.semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .disabled(!canSend)
        .accessibilityLabel("Invia")
        .accessibilityIdentifier("addFood.send")
        .padding(5)
    }

    private var canSend: Bool {
        !isBusy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submitIfPossible() {
        guard canSend else { return }
        onSend()
    }
}

#Preview {
    @Previewable @State var text = ""
    @Previewable @FocusState var isFocused: Bool
    AssistantDraftEditor(text: $text, isFocused: $isFocused, isBusy: false, onSend: {})
}
