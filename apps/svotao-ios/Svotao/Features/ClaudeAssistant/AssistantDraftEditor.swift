import SwiftUI

struct AssistantDraftEditor: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let isBusy: Bool
    let onSend: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            placeholder
            editor
        }
        .overlay(alignment: .bottomTrailing) { sendButton }
        .background(Color(.secondarySystemGroupedBackground), in: shape)
        .overlay { shape.strokeBorder(Color(.separator), lineWidth: 1) }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    private var editor: some View {
        TextEditor(text: $text)
            .scrollContentBackground(.hidden)
            .focused(isFocused)
            .padding(.horizontal, 11)
            .padding(.top, 8)
            .padding(.bottom, 52)
            .accessibilityLabel("Chiedi a Claude")
            .accessibilityIdentifier("addFood.composer")
    }

    @ViewBuilder
    private var placeholder: some View {
        if text.isEmpty {
            Text("Chiedi a Claude…")
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var sendButton: some View {
        Button(action: submitIfPossible) {
            Image(systemName: "arrow.up")
                .font(.body.weight(.semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .disabled(!canSend)
        .accessibilityLabel("Invia")
        .accessibilityIdentifier("addFood.send")
        .padding(8)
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
