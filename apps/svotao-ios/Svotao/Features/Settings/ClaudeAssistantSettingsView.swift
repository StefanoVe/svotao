import MealAssistant
import SwiftUI

struct ClaudeAssistantSettingsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(AppDependencies.assistantEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var assistantEnabled = false
    @AppStorage(AppDependencies.bridgeAddressKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var address = ""

    @State private var hasSavedPassword = false
    @State private var isChangingPassword = false
    @State private var passwordDraft = ""
    @State private var passwordError: String?
    @State private var isVerifying = false
    @State private var verification: VerificationResult?

    private let passwordStore = BridgeCredentialStore()

    var body: some View {
        Form {
            Section {
                Toggle("Usa Claude", isOn: $assistantEnabled)
                    .accessibilityIdentifier("settings.assistant.enabled")
                addressField
                passwordField
            } header: {
                Text("Assistente Claude")
            } footer: {
                Text("Il testo e le foto delle richieste vengono inviati al tuo server e da lì ad Anthropic (Claude). Le foto non vengono salvate.")
            }

            Section {
                verifyButton
                if let verification {
                    Label {
                        Text(verification.message)
                    } icon: {
                        Image(systemName: verification.systemImage)
                    }
                    .foregroundStyle(verification.tint)
                }
            }
        }
        .navigationTitle("Assistente Claude")
        .onAppear {
            hasSavedPassword = AppDependencies.shared.bridgeCredentials.password() != nil
        }
        .onChange(of: address) { _, _ in
            verification = nil
        }
        .onChange(of: verification) { _, newValue in
            announce(newValue)
        }
    }

    private var addressField: some View {
        VStack(alignment: .leading, spacing: 6) {
            if dynamicTypeSize.isAccessibilitySize {
                Text("Indirizzo del server")
                addressInput
            } else {
                LabeledContent("Indirizzo del server") {
                    addressInput
                }
            }
            FieldError(addressError)
        }
    }

    private var addressInput: some View {
        TextField(
            "",
            text: $address,
            prompt: Text("https://…"),
            axis: dynamicTypeSize.isAccessibilitySize ? .vertical : .horizontal
        )
        .keyboardType(.URL)
        .textContentType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("settings.assistant.address")
    }

    @ViewBuilder
    private var passwordField: some View {
        if hasSavedPassword && !isChangingPassword {
            LabeledContent("Password") {
                HStack {
                    Text("Password salvata")
                        .foregroundStyle(.secondary)
                    Button("Cambia") {
                        startChangingPassword()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                SecureField("Password", text: $passwordDraft)
                    .textContentType(.password)
                    .onSubmit {
                        persistPasswordDraft()
                    }
                    .accessibilityIdentifier("settings.assistant.password")
                FieldError(passwordError)
            }
        }
    }

    private var verifyButton: some View {
        Button {
            Task { await verifyConnection() }
        } label: {
            HStack {
                Text("Verifica")
                Spacer()
                if isVerifying {
                    ProgressView()
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(parsedAddress == nil || isVerifying)
        .accessibilityIdentifier("settings.assistant.verify")
    }

    private var parsedAddress: BridgeAddress? {
        try? BridgeAddress.parse(address)
    }

    private var addressError: String? {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do {
            _ = try BridgeAddress.parse(address)
            return nil
        } catch BridgeAddressError.insecureScheme {
            return "L'indirizzo deve iniziare con https://"
        } catch {
            return "Indirizzo non valido"
        }
    }

    private func startChangingPassword() {
        isChangingPassword = true
        passwordDraft = ""
        passwordError = nil
    }

    @discardableResult
    private func persistPasswordDraft() -> Bool {
        let password = passwordDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !password.isEmpty else { return true }
        do {
            try passwordStore.save(password)
        } catch {
            passwordError = "Operazione non riuscita."
            return false
        }
        passwordDraft = ""
        passwordError = nil
        hasSavedPassword = true
        isChangingPassword = false
        verification = nil
        return true
    }

    private func verifyConnection() async {
        isVerifying = true
        defer { isVerifying = false }
        verification = nil
        guard persistPasswordDraft(), let parsedAddress else {
            verification = .failed
            return
        }
        let client = BridgeClient(
            address: parsedAddress,
            transport: AppDependencies.shared.bridgeTransport,
            credentials: AppDependencies.shared.bridgeCredentials,
            clock: ContinuousClock())
        do {
            try await client.health()
            try await client.authStatus()
            verification = .connected
        } catch {
            verification = VerificationResult(error)
        }
    }

    private func announce(_ result: VerificationResult?) {
        guard let result else { return }
        AccessibilityNotification.Announcement(String(localized: result.message)).post()
    }
}

private enum VerificationResult: Equatable {
    case connected
    case passwordRejected
    case unreachable
    case failed

    init(_ error: Error) {
        guard let bridgeError = error as? BridgeError else {
            self = .failed
            return
        }
        switch bridgeError {
        case .unauthorized: self = .passwordRejected
        case .unreachable: self = .unreachable
        case .failed, .cancelled: self = .failed
        }
    }

    var message: LocalizedStringResource {
        switch self {
        case .connected: LocalizedStringResource("Connessione riuscita")
        case .passwordRejected: LocalizedStringResource("Password del bridge non valida")
        case .unreachable: LocalizedStringResource("Assistente non raggiungibile")
        case .failed: LocalizedStringResource("Assistente non riuscito")
        }
    }

    var systemImage: String {
        self == .connected ? "checkmark.circle" : "exclamationmark.triangle"
    }

    var tint: Color {
        self == .connected ? .primary : Color("Warning")
    }
}

#Preview {
    NavigationStack {
        ClaudeAssistantSettingsView()
    }
}
