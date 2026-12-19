import AVFoundation
import LabelParser
import MealAssistant
import PhotosUI
import SwiftUI
import UIKit

enum CameraNotice: Equatable {
    case frameBarcode
    case notRecognised
    case unreadable
}

struct UnifiedCameraView: View {
    private let assistantAvailable: Bool
    private let forcedClaude: Bool
    private let claudeNote: String?
    private let onBarcode: (String) -> Void
    private let onLabelTable: (ParsedLabel, [OCRLine]) -> Void
    private let onPhoto: (EncodedPhoto, String?) -> Void
    private let onNotRecognised: () -> Void
    private let onCancel: () -> Void

    @State private var scanner = CameraScannerHandle()
    @State private var cameraChecked = false
    @State private var scannerUnavailable = false
    @State private var isAnalysing = false
    @State private var notice: CameraNotice?
    @State private var pickerItem: PhotosPickerItem?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        assistantAvailable: Bool,
        forcedClaude: Bool = false,
        claudeNote: String? = nil,
        notice: CameraNotice? = nil,
        onBarcode: @escaping (String) -> Void,
        onLabelTable: @escaping (ParsedLabel, [OCRLine]) -> Void,
        onPhoto: @escaping (EncodedPhoto, String?) -> Void,
        onNotRecognised: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.assistantAvailable = assistantAvailable
        self.forcedClaude = forcedClaude
        self.claudeNote = claudeNote
        self.onBarcode = onBarcode
        self.onLabelTable = onLabelTable
        self.onPhoto = onPhoto
        self.onNotRecognised = onNotRecognised
        self.onCancel = onCancel
        _notice = State(initialValue: notice)
    }

    private var cameraAvailable: Bool {
        CameraScannerRepresentable.isAvailable && !scannerUnavailable
    }

    private var uiTestPhoto: Data? {
        #if DEBUG
        AssistantUITestSupport.cameraPhoto()
        #else
        nil
        #endif
    }

    var body: some View {
        liveLayer
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .clipped()
            .overlay(alignment: .top) { topBar }
            .overlay(alignment: .bottom) { bottomPanel }
            .task {
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                }
                cameraChecked = true
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { await importPicked(item) }
            }
    }

    @ViewBuilder
    private var liveLayer: some View {
        if !cameraChecked {
            ProgressView()
        } else if let photo = uiTestPhoto, let image = UIImage(data: photo) {
            Color.clear
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .ignoresSafeArea()
        } else if uiTestPhoto != nil {
            Color.clear
        } else if cameraAvailable {
            CameraScannerRepresentable(
                handle: scanner,
                reportsLiveBarcodes: !forcedClaude,
                onBarcode: onBarcode,
                onUnavailable: { scannerUnavailable = true })
                .ignoresSafeArea()
        } else {
            ContentUnavailableView {
                Label("Fotocamera non disponibile", systemImage: "camera.fill")
            } actions: {
                importButton
            }
        }
    }

    private var topBar: some View {
        ZStack {
            Text("Fotocamera")
                .font(.headline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 56)
            HStack {
                Button(action: onCancel) {
                    Label("Chiudi", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityIdentifier("camera.close")
                Spacer()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal)
    }

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            statusText
            controlsRow
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.regularMaterial)
    }

    @ViewBuilder
    private var controlsRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 16) {
                shutterButton
                importButton
            }
            .frame(maxWidth: .infinity)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 32) {
                    importButton
                    shutterButton
                }
                VStack(spacing: 16) {
                    shutterButton
                    importButton
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var statusText: some View {
        if isAnalysing {
            ProgressView("Analizzo la foto…")
                .frame(maxWidth: .infinity)
        } else if let notice {
            Text(message(for: notice))
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("camera.notice")
            if notice == .notRecognised {
                Button("Cerca a mano", action: onNotRecognised)
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("camera.notice.manual")
            }
        } else {
            Text(hint)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
    }

    private var hint: LocalizedStringKey {
        forcedClaude ? "Fotografa la confezione" : "Inquadra un codice a barre, una tabella o un piatto"
    }

    private func message(for notice: CameraNotice) -> LocalizedStringKey {
        switch notice {
        case .frameBarcode: "Inquadra il codice a barre"
        case .notRecognised: "Non riconosciuto: inquadra il codice a barre o la tabella"
        case .unreadable: "Non riesco a leggere l'immagine. Riprova."
        }
    }

    private var shutterButton: some View {
        Button {
            Task { await takePhoto() }
        } label: {
            Label("Scatta foto", systemImage: "camera.circle.fill")
                .labelStyle(.iconOnly)
                .font(.system(size: 64))
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(isAnalysing || !(cameraAvailable || uiTestPhoto != nil))
        .accessibilityIdentifier("camera.shutter")
    }

    private var importButton: some View {
        PhotosPicker(selection: $pickerItem, matching: .images) {
            Label("Importa foto", systemImage: "photo.on.rectangle")
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .disabled(isAnalysing)
        .accessibilityIdentifier("camera.import")
    }

    private func takePhoto() async {
        if let photo = uiTestPhoto {
            await analyse(photo)
            return
        }
        guard let image = try? await scanner.capturePhoto(),
              let data = image.jpegData(compressionQuality: 1)
        else {
            notice = .unreadable
            return
        }
        await analyse(data)
    }

    private func importPicked(_ item: PhotosPickerItem) async {
        pickerItem = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            notice = .unreadable
            return
        }
        await analyse(data)
    }

    private func analyse(_ photo: Data) async {
        isAnalysing = true
        notice = nil
        defer { isAnalysing = false }
        do {
            let result = try await StillImageRouter.route(
                photo: photo, forcedClaude: forcedClaude, assistantAvailable: assistantAvailable)
            handle(result, photo: photo)
        } catch {
            notice = .unreadable
        }
    }

    private func handle(_ result: StillImageResult, photo: Data) {
        switch result {
        case .barcode(let code):
            onBarcode(code)
        case .labelTable(let parsed, let lines):
            onLabelTable(parsed, lines)
        case .claude:
            sendToClaude(photo)
        case .notRecognised:
            notice = .notRecognised
        }
    }

    private func sendToClaude(_ photo: Data) {
        guard let encoded = try? PhotoEncoder.encode(photo) else {
            notice = .unreadable
            return
        }
        onPhoto(encoded, claudeNote)
    }
}
