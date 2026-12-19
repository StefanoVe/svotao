import FoodLookup
import MealAssistant
import NutritionCore
import SwiftData
import SwiftUI

enum BarcodeProduct {
    case library(Food)
    case online(RemoteProduct)
}

struct BarcodeResultView: View {
    let code: String
    let day: Date
    let slot: MealSlot
    var assistantAvailable = false
    var onFound: ((BarcodeProduct) -> Void)? = nil
    var onPhoto: ((EncodedPhoto, String?) -> Void)? = nil
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.appDependencies) private var dependencies
    @State private var phase: Phase = .searching
    @State private var isCameraPresented = false

    private enum Phase {
        case searching
        case product(BarcodeProduct)
        case notFound(offline: Bool)
        case failed
    }

    private var canAskClaude: Bool {
        assistantAvailable && onPhoto != nil
    }

    var body: some View {
        Group {
            switch phase {
            case .searching:
                ProgressView("Cerco il prodotto \(code)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .product(.library(let food)):
                LogFoodScreen(subject: .food(food), day: day, slot: slot, origin: .barcode, onLogged: onDone)
            case .product(.online(let product)):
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
        .fullScreenCover(isPresented: $isCameraPresented) {
            UnifiedCameraView(
                assistantAvailable: true,
                forcedClaude: true,
                claudeNote: code,
                onBarcode: { _ in isCameraPresented = false },
                onLabelTable: { _, _ in isCameraPresented = false },
                onPhoto: { photo, note in
                    isCameraPresented = false
                    onPhoto?(photo, note)
                },
                onNotRecognised: { isCameraPresented = false },
                onCancel: { isCameraPresented = false })
        }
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

            if canAskClaude {
                Button {
                    isCameraPresented = true
                } label: {
                    Label("Chiedi a Claude con una foto", systemImage: "text.bubble")
                }
                .buttonStyle(.bordered)
            }

            NavigationLink {
                FoodFormView(mode: .createAndLog(day: day, slot: slot), onDone: onDone, barcode: code)
            } label: {
                Label("Inserisci a mano", systemImage: "square.and.pencil")
            }
            .buttonStyle(.bordered)
        }
    }

    private func resolve() async {
        if let food = try? FoodRepository(context: context).food(barcode: code) {
            show(.library(food))
            return
        }
        guard dependencies.isOnline else {
            phase = .notFound(offline: true)
            return
        }
        switch await dependencies.makeBarcodeLookup().lookup(code) {
        case .found(let product): show(.online(product))
        case .notFound: phase = .notFound(offline: false)
        case .failed: phase = .failed
        }
    }

    private func show(_ product: BarcodeProduct) {
        if let onFound {
            onFound(product)
        } else {
            phase = .product(product)
        }
    }
}
