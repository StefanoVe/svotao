import FoundationModels

/// Availability of the on-device system language model (research R6, FR-022).
/// The AI entry points are shown only when the model is `available`; otherwise the UI
/// explains why and points to label scan, barcode and manual entry.
enum AssistantAvailability: Equatable {
    case available
    case unavailable(Reason)

    enum Reason: Equatable {
        case deviceNotEligible
        case appleIntelligenceOff
        case modelNotReady
        case unknown
    }

    static func current() -> AssistantAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .unavailable(.deviceNotEligible)
            case .appleIntelligenceNotEnabled: return .unavailable(.appleIntelligenceOff)
            case .modelNotReady: return .unavailable(.modelNotReady)
            @unknown default: return .unavailable(.unknown)
            }
        }
    }

    static var isAvailable: Bool { current() == .available }

    /// Italian explanation for the user. `nil` when the model is available.
    var explanation: String? {
        switch self {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            String(localized: "Questo dispositivo non supporta l'assistente intelligente, quindi le funzioni AI non sono disponibili.")
        case .unavailable(.appleIntelligenceOff):
            String(localized: "Apple Intelligence è disattivata. Attivala in Impostazioni per usare l'assistente.")
        case .unavailable(.modelNotReady):
            String(localized: "Il modello non è ancora pronto. Riprova più tardi, quando il download sarà completato.")
        case .unavailable(.unknown):
            String(localized: "L'assistente intelligente non è disponibile in questo momento.")
        }
    }

    /// Shown next to the explanation: the AI-free ways to log food (FR-022).
    static let alternatives = String(localized:
        "Puoi comunque registrare il cibo con «Scansiona etichetta», «Scansiona codice a barre» o «Inserisci a mano».")
}
