import SwiftUI

struct AssistantComposer: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let isBusy: Bool
    let onSend: () -> Void
    let onCamera: () -> Void
    let onExitClaudeMode: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                actionCapsule
                field
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var actionCapsule: some View {
        HStack(spacing: 0) {
            messageToggle
            cameraButton
        }
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var messageToggle: some View {
        Button(action: onExitClaudeMode) {
            Label(String(localized: SvotaoAction.message.title), systemImage: "text.bubble.fill")
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityValue("Attivo")
        .accessibilityAddTraits(.isSelected)
        .accessibilityIdentifier("addFood.message")
    }

    private var cameraButton: some View {
        Button(action: onCamera) {
            Label(SvotaoAction.camera)
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityIdentifier("addFood.camera")
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("Chiedi a Claude…", text: $text)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .focused(isFocused)
                .submitLabel(.send)
                .onSubmit(submitIfPossible)
                .accessibilityIdentifier("addFood.composer")
                .padding(.vertical, 11)
                .padding(.leading, 16)
            sendButton
        }
        .frame(minHeight: 44)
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

#Preview("Vuoto") {
    @Previewable @State var text = ""
    @Previewable @FocusState var isFocused: Bool
    AssistantComposer(
        text: $text,
        isFocused: $isFocused,
        isBusy: false,
        onSend: {},
        onCamera: {},
        onExitClaudeMode: {})
}

#Preview("Con testo, occupato") {
    @Previewable @State var text = "due uova e un caffè"
    @Previewable @FocusState var isFocused: Bool
    AssistantComposer(
        text: $text,
        isFocused: $isFocused,
        isBusy: true,
        onSend: {},
        onCamera: {},
        onExitClaudeMode: {})
}
