import AVFoundation
import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI
import UIKit
import VisionKit

/// Barcode scanner (T046). On the first recognised code: the personal library first (personal version wins),
/// then Open Food Facts, then, when the product is unknown or the device is offline, the label scan.
struct BarcodeScanView: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.appDependencies) private var dependencies
    @State private var scannedCode: String?
    @State private var route: ScanRoute?
    @State private var cameraChecked = false
    @State private var scannerReady = false
    @State private var scannerUnavailable = false

    /// Where the scan leads. Popping a pushed view clears the route and re-arms the scanner.
    private enum ScanRoute: Identifiable, Hashable {
        case library(Food)
        case remote(RemoteProduct)
        case fallback(ScanFallback)

        var id: String {
            switch self {
            case .library(let food): "library-\(food.id)"
            case .remote(let product): "remote-\(product.barcode)"
            case .fallback(let info): "fallback-\(info.barcode)"
            }
        }

        // Identity is the id: RemoteProduct and LookupOutcome are not Hashable.
        static func == (lhs: ScanRoute, rhs: ScanRoute) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var body: some View {
        Group {
            if let scannedCode {
                ProgressView("Cerco il prodotto \(scannedCode)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !cameraChecked {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if scannerUnavailable || !scannerReady {
                ContentUnavailableView {
                    Label("Scanner non disponibile", systemImage: "barcode.viewfinder")
                } description: {
                    Text("Questo dispositivo o l'accesso alla fotocamera non permette di leggere i codici a barre.")
                } actions: {
                    labelScanLink
                        .buttonStyle(.borderedProminent)
                }
            } else {
                scanner
            }
        }
        .navigationTitle("Codice a barre")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // isAvailable is false until camera access is decided, so ask first; otherwise a new user never sees the prompt.
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
            scannerReady = BarcodeScannerRepresentable.isAvailable
            cameraChecked = true
        }
        .navigationDestination(item: routeBinding) { route in
            switch route {
            case .library(let food):
                LogFoodView(food: food, day: day, slot: slot, origin: .barcode, onDone: onDone)
            case .remote(let product):
                RemoteProductView(product: product, day: day, slot: slot, origin: .barcode, onDone: onDone)
            case .fallback(let info):
                ScanFallbackView(info: info, day: day, slot: slot, onDone: onDone)
            }
        }
    }

    private var scanner: some View {
        ZStack(alignment: .bottom) {
            BarcodeScannerRepresentable(
                onCode: { code in handle(code) },
                onUnavailable: { scannerUnavailable = true })
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Text("Inquadra il codice a barre")
                    .font(.headline)
                labelScanLink
                    .buttonStyle(.bordered)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
        }
    }

    private var labelScanLink: some View {
        NavigationLink {
            LabelScanFlow(day: day, slot: slot, onDone: onDone)
        } label: {
            Label("Scansiona l'etichetta", systemImage: "text.viewfinder")
        }
    }

    private var routeBinding: Binding<ScanRoute?> {
        Binding(
            get: { route },
            set: { newValue in
                route = newValue
                if newValue == nil { scannedCode = nil }
            })
    }

    private func handle(_ code: String) {
        guard scannedCode == nil else { return }
        scannedCode = code
        Task { await resolve(code) }
    }

    private func resolve(_ code: String) async {
        if let food = try? FoodRepository(context: context).food(barcode: code) {
            route = .library(food)
            return
        }
        switch await dependencies.lookup(barcode: code) {
        case .found(let product):
            route = .remote(product)
        case let other:
            route = .fallback(ScanFallback(barcode: code, reason: other))
        }
    }
}

/// Scan result that did not reach a product: the barcode and why it was not found.
struct ScanFallback: Equatable {
    let barcode: String
    let reason: LookupOutcome
}

/// Explains why the product was not found and offers the label scan. The barcode is copied to the
/// pasteboard on tap. The label scan gets the barcode prefilled, so the new food is linked to it (FR-012).
private struct ScanFallbackView: View {
    let info: ScanFallback
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                Label(message, systemImage: "questionmark.circle")
                LabeledContent("Codice a barre", value: info.barcode)
            } footer: {
                Text("Puoi leggere l'etichetta del prodotto per registrarlo.")
            }
            Section {
                Button {
                    UIPasteboard.general.string = info.barcode
                    copied = true
                } label: {
                    Label(copied ? "Codice copiato" : "Copia il codice", systemImage: "doc.on.doc")
                }
                NavigationLink {
                    LabelScanFlow(day: day, slot: slot, onDone: onDone, prefilledBarcode: info.barcode)
                } label: {
                    Label("Scansiona l'etichetta", systemImage: "text.viewfinder")
                }
            } footer: {
                if copied {
                    Text("Codice copiato negli appunti: incollalo nella scansione dell'etichetta se serve.")
                }
            }
        }
        .navigationTitle("Prodotto non trovato")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var message: String {
        switch info.reason {
        case .notFound:
            String(localized: "Questo prodotto non è su Open Food Facts.")
        case .offline:
            String(localized: "Sei offline: non posso cercare il prodotto online.")
        case .failed(let error):
            error.userMessage
        case .found:
            ""
        }
    }
}

/// VisionKit data scanner for the supported barcode symbologies. `UPC-A` is not a separate VisionKit
/// symbology: VisionKit reports it as `ean13` with a leading zero.
private struct BarcodeScannerRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onUnavailable: () -> Void

    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .itf14])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !context.coordinator.delivered, !controller.isScanning else { return }
        try? controller.startScanning()
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode, onUnavailable: onUnavailable)
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        let onUnavailable: () -> Void
        private(set) var delivered = false

        init(onCode: @escaping (String) -> Void, onUnavailable: @escaping () -> Void) {
            self.onCode = onCode
            self.onUnavailable = onUnavailable
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            deliver(from: allItems, scanner: dataScanner)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            deliver(from: [item], scanner: dataScanner)
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable
        ) {
            onUnavailable()
        }

        private func deliver(from items: [RecognizedItem], scanner: DataScannerViewController) {
            guard !delivered else { return }
            for item in items {
                guard case .barcode(let barcode) = item,
                      let payload = barcode.payloadStringValue,
                      BarcodeValidator.isValid(payload)
                else { continue }
                delivered = true
                scanner.stopScanning()
                onCode(payload)
                return
            }
        }
    }
}
