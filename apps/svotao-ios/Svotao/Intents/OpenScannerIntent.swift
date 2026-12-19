import AppIntents
import Foundation

struct OpenScannerIntent: AppIntent {
    static let title: LocalizedStringResource = "Apri la fotocamera"
    static let description = IntentDescription("Apre Svotao sulla fotocamera per codici a barre, etichette e piatti.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Modalità", default: .label)
    var mode: ScanMode

    init() {}

    init(mode: ScanMode) {
        self.mode = mode
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingScanStore.set(mode)
        return .result()
    }
}
