import AppIntents
import Foundation

/// Opens the app on the label or barcode scanner (contracts/app-intents.md). The app consumes the
/// request with `PendingScanStore.consume()` when it becomes active.
struct OpenScannerIntent: AppIntent {
    static let title: LocalizedStringResource = "Apri lo scanner"
    static let description = IntentDescription("Apre Svotao sullo scanner di etichette o codici a barre.")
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
