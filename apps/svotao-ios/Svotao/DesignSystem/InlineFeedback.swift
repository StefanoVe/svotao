import SwiftUI

/// A short message shown at the bottom of a screen, for save failures and similar feedback (FR-032, R11).
struct InlineFeedback: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case error
        case info
    }

    let id: UUID
    let message: String
    let kind: Kind

    init(id: UUID = UUID(), message: String, kind: Kind = .error) {
        self.id = id
        self.message = message
        self.kind = kind
    }

    var systemImage: String {
        switch kind {
        case .error: "exclamationmark.triangle"
        case .info: "info.circle"
        }
    }
}

extension View {
    /// Shows `binding`'s feedback as a banner in the bottom safe area. It disappears after 4 seconds
    /// or when closed, and VoiceOver announces it when it appears.
    func inlineFeedback(_ binding: Binding<InlineFeedback?>) -> some View {
        modifier(InlineFeedbackModifier(feedback: binding))
    }
}

private struct InlineFeedbackModifier: ViewModifier {
    @Binding var feedback: InlineFeedback?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if let current = feedback {
                    InlineFeedbackBanner(feedback: current) {
                        feedback = nil
                    }
                    .id(current.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: feedback?.id)
            .task(id: feedback?.id) {
                guard feedback != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled {
                    feedback = nil
                }
            }
            .onChange(of: feedback) { _, newValue in
                guard let newValue else { return }
                AccessibilityNotification.Announcement(newValue.message).post()
            }
    }
}

private struct InlineFeedbackBanner: View {
    let feedback: InlineFeedback
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: feedback.systemImage)
                .foregroundStyle(feedback.kind == .error ? Color("Warning") : Color.secondary)
                .accessibilityHidden(true)
            Text(feedback.message)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            SvotaoButton(.close) {
                onClose()
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

/// A footnote row under a field with a validation message. Renders nothing when `message` is nil (FR-032).
struct FieldError: View {
    private let message: String?

    init(_ message: String?) {
        self.message = message
    }

    var body: some View {
        if let message {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color("Warning"))
                    .accessibilityHidden(true)
                Text(message)
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview("Errore") {
    Text("Contenuto della schermata")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .inlineFeedback(.constant(InlineFeedback(message: "Salvataggio non riuscito. Riprova.")))
}

#Preview("Campo con errore") {
    VStack(alignment: .leading) {
        TextField("Grammi", text: .constant(""))
            .textFieldStyle(.roundedBorder)
        FieldError("Inserisci un valore maggiore di zero.")
        FieldError(nil)
    }
    .padding()
}
