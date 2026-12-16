import CoreGraphics
import LabelParser
import PhotosUI
import SwiftUI
import UIKit
import VisionKit

/// Where the label image comes from. The camera is used in the app; UI tests launch with
/// `-uiTestLabelImage <name>` and get a bundled image instead (T030).
@MainActor
protocol ImageSource: AnyObject {
    /// True when the image is read as soon as the screen appears, without a tap.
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

/// Still photos from the VisionKit live scanner (its `capturePhoto()`).
@MainActor
final class CameraImageSource: ImageSource {
    /// The scanner shown by `DataScannerRepresentable`. Weak: the view owns it.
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

/// An image bundled with the app, used for UI tests. Name without extension, PNG.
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

/// Chooses the image source from the launch arguments.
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

/// Capture step of the label flow: live preview with a capture button, photo import, and a
/// "Riprova" path when the text cannot be read (T027).
struct LabelScanView: View {
    let source: any ImageSource
    /// Called with a readable label (values found) and its OCR lines.
    var onRecognized: (ParsedLabel, [OCRLine]) -> Void

    @State private var phase: Phase = .ready
    @State private var pickerItem: PhotosPickerItem?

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
                if case .unreadable(let message) = phase {
                    Text(message)
                        .multilineTextAlignment(.center)
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                        .padding(.horizontal)
                }
                if phase == .reading {
                    ProgressView("Lettura in corso…")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                }
                controls
                    .padding()
            }
        }
        .navigationTitle("Scansiona etichetta")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Bundled image (UI tests): read once, without a tap.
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
                    .font(.system(size: 56))
            }
            .disabled(phase == .reading || (!cameraAvailable && !source.capturesAutomatically))
            .accessibilityLabel("Scatta foto")
            .accessibilityIdentifier("labelScan.capture")
        }
    }

    private func capture() async {
        phase = .reading
        do {
            let image = try await source.image()
            await read(image)
        } catch {
            phase = .unreadable(String(localized: "Non riesco a leggere l'immagine. Riprova."))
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
                phase = .unreadable(String(localized: "Immagine non leggibile. Scegline un'altra."))
                return
            }
            await read(cgImage)
        } catch {
            phase = .unreadable(String(localized: "Immagine non leggibile. Scegline un'altra."))
        }
    }

    /// OCR and parse. Hands over the result when some nutrient values were found; otherwise
    /// asks for a retry.
    private func read(_ image: CGImage) async {
        phase = .reading
        do {
            let lines = try await LabelOCR.recognize(image)
            let parsed = LabelParser.parse(lines)
            if parsed.values.isEmpty {
                phase = .unreadable(String(localized:
                    "Non trovo una tabella nutrizionale. Inquadra la tabella con più luce e riprova."))
                return
            }
            onRecognized(parsed, lines)
        } catch {
            phase = .unreadable(String(localized: "Lettura non riuscita. Riprova."))
        }
    }
}

/// VisionKit live scanner in text mode. The scanner is handed to the camera source so that a
/// still can be captured from it.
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
