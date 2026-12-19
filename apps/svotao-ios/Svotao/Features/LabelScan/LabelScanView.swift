import CoreGraphics
import LabelParser
import PhotosUI
import SwiftUI
import UIKit
import VisionKit

@MainActor
protocol ImageSource: AnyObject {
    var capturesAutomatically: Bool { get }
    func image() async throws -> CGImage
}

enum LabelScanError: LocalizedError {
    case cameraUnavailable
    case unreadableImage
    case imageMissing(String)

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable: String(localized: "La fotocamera non è disponibile.")
        case .unreadableImage: String(localized: "Immagine non leggibile.")
        case .imageMissing(let name): String(localized: "Immagine di prova mancante: \(name).")
        }
    }
}

@MainActor
final class CameraImageSource: ImageSource {
    private weak var scanner: DataScannerViewController?

    var capturesAutomatically: Bool { false }

    func attach(_ scanner: DataScannerViewController) {
        self.scanner = scanner
    }

    func image() async throws -> CGImage {
        guard let scanner, scanner.isScanning else { throw LabelScanError.cameraUnavailable }
        let photo = try await scanner.capturePhoto()
        guard let cgImage = LabelImage.cgImage(from: photo) else { throw LabelScanError.unreadableImage }
        return cgImage
    }
}

@MainActor
final class BundledImageSource: ImageSource {
    private let name: String

    init(name: String) {
        self.name = name
    }

    var capturesAutomatically: Bool { true }

    func image() async throws -> CGImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let uiImage = UIImage(contentsOfFile: url.path),
              let cgImage = LabelImage.cgImage(from: uiImage)
        else { throw LabelScanError.imageMissing(name) }
        return cgImage
    }
}

enum LabelScanLaunch {
    static let imageArgument = "-uiTestLabelImage"

    @MainActor
    static func makeSource() -> any ImageSource {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: imageArgument), arguments.indices.contains(index + 1) {
            return BundledImageSource(name: arguments[index + 1])
        }
        return CameraImageSource()
    }
}

struct LabelScanView: View {
    let source: any ImageSource
    var onRecognized: (ParsedLabel, [OCRLine]) -> Void

    @State private var phase: Phase = .ready
    @State private var pickerItem: PhotosPickerItem?
    @State private var feedback: InlineFeedback?

    private enum Phase: Equatable {
        case ready
        case reading
        case unreadable(String)
    }

    private var cameraAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        ZStack {
            if let camera = source as? CameraImageSource, cameraAvailable {
                DataScannerRepresentable(camera: camera)
                    .ignoresSafeArea()
            } else {
                ContentUnavailableView(
                    "Fotocamera non disponibile",
                    systemImage: "camera.fill",
                    description: Text("Importa una foto della tabella nutrizionale."))
            }
            VStack {
                Spacer()
                if phase == .reading {
                    ProgressView("Lettura in corso…")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                }
                controls
                    .padding()
            }
        }
        .inlineFeedback($feedback)
        .navigationTitle("Scansiona etichetta")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if source.capturesAutomatically { await capture() }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await importPicked(item) }
        }
    }

    private var controls: some View {
        HStack(spacing: 24) {
            if case .unreadable = phase {
                Button("Riprova") {
                    phase = .ready
                    if source.capturesAutomatically { Task { await capture() } }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("labelScan.retry")
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Importa foto", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(.bordered)
            .disabled(phase == .reading)
            .accessibilityIdentifier("labelScan.import")

            Button { Task { await capture() } } label: {
                Label("Scatta", systemImage: "camera.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.largeTitle)
                    .imageScale(.large)
            }
            .disabled(phase == .reading || (!cameraAvailable && !source.capturesAutomatically))
            .accessibilityLabel("Scatta foto")
            .accessibilityIdentifier("labelScan.capture")
        }
    }

    private func fail(_ message: String) {
        phase = .unreadable(message)
        feedback = InlineFeedback(message: message)
    }

    private func capture() async {
        phase = .reading
        do {
            let image = try await source.image()
            await read(image)
        } catch {
            fail(String(localized: "Non riesco a leggere l'immagine. Riprova."))
        }
    }

    private func importPicked(_ item: PhotosPickerItem) async {
        pickerItem = nil
        phase = .reading
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data),
                  let cgImage = LabelImage.cgImage(from: uiImage)
            else {
                fail(String(localized: "Immagine non leggibile. Scegline un'altra."))
                return
            }
            await read(cgImage)
        } catch {
            fail(String(localized: "Immagine non leggibile. Scegline un'altra."))
        }
    }

    private func read(_ image: CGImage) async {
        phase = .reading
        do {
            let lines = try await LabelOCR.recognize(image)
            let parsed = LabelParser.parse(lines)
            if parsed.values.isEmpty {
                fail(String(localized:
                    "Non trovo una tabella nutrizionale. Inquadra la tabella con più luce e riprova."))
                return
            }
            onRecognized(parsed, lines)
        } catch {
            fail(String(localized: "Lettura non riuscita. Riprova."))
        }
    }
}

struct DataScannerRepresentable: UIViewControllerRepresentable {
    let camera: CameraImageSource

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text(languages: LabelOCR.languages)],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: false)
        camera.attach(scanner)
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        guard !scanner.isScanning else { return }
        try? scanner.startScanning()
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: ()) {
        scanner.stopScanning()
    }
}
