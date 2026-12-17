import NutritionCore
import FoodLookup
import SwiftData
import SwiftUI

/// What a scanned (or typed) barcode leads to: the library first, then Open Food Facts and YAZIO.
/// Shared by the scanner (`BarcodeScanView`) and the DEBUG menu, so both run the same flow (T039, T041).
struct BarcodeResultView: View {
    let code: String
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.appDependencies) private var dependencies
    @State private var phase: Phase = .searching

    private enum Phase {
        case searching
        case food(Food)
        case remote(RemoteProduct)
        case notFound(offline: Bool)
        case failed
    }

    var body: some View {
        Group {
            switch phase {
            case .searching:
                ProgressView("Cerco il prodotto \(code)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .food(let food):
                LogFoodScreen(subject: .food(food), day: day, slot: slot, origin: .barcode, onLogged: onDone)
            case .remote(let product):
                LogFoodScreen(subject: .remote(product), day: day, slot: slot, origin: .barcode, onLogged: onDone)
            case .notFound(let offline):
                unavailable(
                    title: "Prodotto non trovato",
                    note: offline
                        ? "Offline: non posso cercare il prodotto online."
                        : "Questo prodotto non è su Open Food Facts né su YAZIO.")
            case .failed:
                unavailable(
                    title: "Ricerca non riuscita",
                    note: "Il servizio online non ha risposto. Riprova più tardi.")
            }
        }
        .navigationTitle("Codice a barre")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: code) { await resolve() }
    }

    private func unavailable(title: LocalizedStringKey, note: LocalizedStringKey) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "barcode.viewfinder")
        } description: {
            VStack(spacing: 6) {
                Text(note)
                Text(code).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
        } actions: {
            NavigationLink {
                LabelScanFlow(day: day, slot: slot, onDone: onDone, prefilledBarcode: code)
            } label: {
                Label("Scansiona etichetta", systemImage: "text.viewfinder")
            }
            .buttonStyle(.borderedProminent)

            NavigationLink {
                FoodFormView(mode: .createAndLog(day: day, slot: slot), onDone: onDone, barcode: code)
            } label: {
                Label("Inserisci a mano", systemImage: "square.and.pencil")
            }
            .buttonStyle(.bordered)
        }
    }

    /// Library first (the personal version wins); the online sources only when the device is online.
    private func resolve() async {
        if let food = try? FoodRepository(context: context).food(barcode: code) {
            phase = .food(food)
            return
        }
        guard dependencies.isOnline else {
            phase = .notFound(offline: true)
            return
        }
        switch await dependencies.makeBarcodeLookup().lookup(code) {
        case .found(let product): phase = .remote(product)
        case .notFound: phase = .notFound(offline: false)
        case .failed: phase = .failed
        }
    }
}
