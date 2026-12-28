import MealAssistant
import SwiftUI

struct ClaudeAssistantSettingsView: View {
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
        List {
            Section {
                Toggle(isOn: $assistantEnabled) {
                    SettingsRow("Usa Claude", systemImage: "text.bubble.fill")
                }
                .accessibilityIdentifier("settings.assistant.enabled")
            } footer: {
                Text("Il testo e le foto delle richieste vengono inviati al tuo server e da lì ad Anthropic (Claude). Le foto non vengono salvate.")
            }

            Section {
                addressRow
                passwordRow
            } header: {
                Text("Il tuo server")
            }

            Section {
                verifyButton
                if let verification {
                    SettingsNotice(
                        String(localized: verification.message),
                        systemImage: verification.systemImage,
                        tint: verification.tint)
                }
            }
        }
        .diaryScreenStyle()
        .scrollDismissesKeyboard(.interactively)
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

    private var addressRow: some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(systemImage: "network")
            VStack(alignment: .leading, spacing: 4) {
                Text("Indirizzo del server")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                addressInput
                FieldError(addressError)
            }
        }
    }

    private var addressInput: some View {
        TextField("Indirizzo del server", text: $address, prompt: Text("https://…"))
            .font(.body)
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("settings.assistant.address")
    }

    private var passwordRow: some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(systemImage: "key.fill")
            VStack(alignment: .leading, spacing: 4) {
                Text("Password")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                passwordInput
            }
        }
    }

    @ViewBuilder
    private var passwordInput: some View {
        if hasSavedPassword && !isChangingPassword {
            HStack {
                Text("Password salvata")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cambia") {
                    startChangingPassword()
                }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                SecureField("Password", text: $passwordDraft, prompt: Text("Inserisci la password"))
                    .font(.body)
                    .textContentType(.password)
                    .onSubmit {
                        persistPasswordDraft()
                    }
                    .accessibilityLabel("Password")
                    .accessibilityIdentifier("settings.assistant.password")
                FieldError(passwordError)
            }
        }
    }

    private var verifyButton: some View {
        Button {
            Task { await verifyConnection() }
        } label: {
            HStack(spacing: 12) {
                SettingsActionLabel("Verifica connessione", systemImage: "checkmark.shield.fill")
                if isVerifying {
                    ProgressView()
                }
            }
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
            return String(localized: "L'indirizzo deve iniziare con https://")
        } catch {
            return String(localized: "Indirizzo non valido")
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
            passwordError = String(localized: "Operazione non riuscita.")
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
        self == .connected ? .accentColor : Color("Warning")
    }
}

#Preview {
    NavigationStack {
        ClaudeAssistantSettingsView()
    }
}
