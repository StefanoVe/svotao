import AVFoundation
import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI
import VisionKit

/// Barcode scanner (T039). On the first recognised code the result view takes over: the library, then
/// Open Food Facts and YAZIO, then the logging screen or the not-found state (`BarcodeResultView`).
struct BarcodeScanView: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void

    @State private var scannedCode: String?
    @State private var cameraChecked = false
    @State private var scannerReady = false
    @State private var scannerUnavailable = false

    var body: some View {
        Group {
            if !cameraChecked {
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
            } else if scannedCode == nil {
                scanner
            } else {
                // While the result is pushed the scanner is removed, so popping back builds a fresh one.
                Color(.systemBackground)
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
        .navigationDestination(isPresented: resultBinding) {
            BarcodeResultView(code: scannedCode ?? "", day: day, slot: slot, onDone: onDone)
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
                    .lineLimit(1)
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

    /// Pushed while a code is being resolved. Popping it clears the code and re-arms the scanner.
    private var resultBinding: Binding<Bool> {
        Binding(
            get: { scannedCode != nil },
            set: { if !$0 { scannedCode = nil } })
    }

    private func handle(_ code: String) {
        guard scannedCode == nil else { return }
        scannedCode = code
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
