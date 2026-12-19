import MealAssistant
import SwiftUI

struct AssistantFailureNote: View {
    private let failure: AssistantFailure
    private let onRetry: () -> Void
    private let onSearchManually: () -> Void
    private let onDismiss: () -> Void

    init(
        failure: AssistantFailure,
        onRetry: @escaping () -> Void,
        onSearchManually: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.failure = failure
        self.onRetry = onRetry
        self.onSearchManually = onSearchManually
        self.onDismiss = onDismiss
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            messageRow
            actions
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.note")
        .task {
            AccessibilityNotification.Announcement(String(localized: messageResource)).post()
        }
    }

    private var messageRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: feedback.systemImage)
                .foregroundStyle(Color("Warning"))
                .padding(.top, 12)
                .accessibilityHidden(true)
            Text(messageResource)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            SvotaoButton(.close, perform: onDismiss)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("assistant.note.dismiss")
        }
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                actionButtons
            }
            VStack(alignment: .leading, spacing: 8) {
                actionButtons
            }
        }
    }

    private var actionButtons: some View {
        Group {
            Button("Riprova", action: onRetry)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("assistant.retry")
            Button(action: onSearchManually) {
                Text("Cerca a mano")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("assistant.note.manual")
        }
    }

    private var feedback: InlineFeedback {
        InlineFeedback(message: String(localized: messageResource))
    }

    private var messageResource: LocalizedStringResource {
        switch failure {
        case .unauthorized: "Password del bridge non valida"
        case .unreachable: "Assistente non raggiungibile"
        case .failed: "Assistente non riuscito"
        case .noFood: "Nessun alimento riconosciuto"
        }
    }
}

#Preview("Assistente non raggiungibile") {
    VStack {
        Spacer()
        AssistantFailureNote(failure: .unreachable, onRetry: {}, onSearchManually: {}, onDismiss: {})
    }
}

#Preview("Nessun alimento, testo grande") {
    VStack {
        Spacer()
        AssistantFailureNote(failure: .noFood, onRetry: {}, onSearchManually: {}, onDismiss: {})
    }
    .environment(\.dynamicTypeSize, .accessibility3)
}
