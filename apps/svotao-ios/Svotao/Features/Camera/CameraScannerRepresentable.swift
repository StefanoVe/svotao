import FoodLookup
import SwiftUI
import UIKit
import VisionKit

enum CameraScannerError: Error {
    case notScanning
}

@MainActor
final class CameraScannerHandle {
    private weak var scanner: DataScannerViewController?

    func attach(_ scanner: DataScannerViewController) {
        self.scanner = scanner
    }

    func capturePhoto() async throws -> UIImage {
        guard let scanner, scanner.isScanning else { throw CameraScannerError.notScanning }
        return try await scanner.capturePhoto()
    }
}

struct CameraScannerRepresentable: UIViewControllerRepresentable {
    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    let handle: CameraScannerHandle
    let reportsLiveBarcodes: Bool
    let onBarcode: (String) -> Void
    let onUnavailable: () -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [
                .barcode(symbologies: [.ean13, .ean8, .upce, .itf14]),
                .text(languages: LabelOCR.languages),
            ],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: false)
        controller.delegate = context.coordinator
        handle.attach(controller)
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
        Coordinator(reportsLiveBarcodes: reportsLiveBarcodes, onCode: onBarcode, onUnavailable: onUnavailable)
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let reportsLiveBarcodes: Bool
        let onCode: (String) -> Void
        let onUnavailable: () -> Void
        private(set) var delivered = false

        init(reportsLiveBarcodes: Bool, onCode: @escaping (String) -> Void, onUnavailable: @escaping () -> Void) {
            self.reportsLiveBarcodes = reportsLiveBarcodes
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
            guard reportsLiveBarcodes, !delivered else { return }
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
