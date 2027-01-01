import AVFoundation
import FoodLookup
import SwiftUI
import UIKit

@MainActor
final class CameraHandle {
    private var session: CameraSession?

    func attach(_ session: CameraSession) {
        self.session = session
    }

    func capturePhoto() async throws -> Data {
        guard let session else { throw CameraError.unavailable }
        return try await session.capturePhoto()
    }

    func beginZoom() {
        let session = session
        Task { await session?.beginZoom() }
    }

    func zoom(by scale: CGFloat) {
        let session = session
        Task { await session?.zoom(by: scale) }
    }
}

final class CameraPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        unsafeDowncast(layer, to: AVCaptureVideoPreviewLayer.self)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        previewLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        previewLayer.videoGravity = .resizeAspectFill
    }

    func configureConnection(stabilization: AVCaptureVideoStabilizationMode) {
        guard let connection = previewLayer.connection else { return }
        if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if connection.isVideoStabilizationSupported {
            connection.preferredVideoStabilizationMode = stabilization
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let handle: CameraHandle
    let reportsLiveBarcodes: Bool
    let onBarcode: (String) -> Void
    let onUnavailable: () -> Void

    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView(frame: .zero)
        let session = CameraSession()
        view.previewLayer.session = session.session
        handle.attach(session)
        context.coordinator.start(session: session, previewView: view)
        return view
    }

    func updateUIView(_ view: CameraPreviewView, context: Context) {}

    static func dismantleUIView(_ view: CameraPreviewView, coordinator: Coordinator) {
        coordinator.stop()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            handle: handle,
            reportsLiveBarcodes: reportsLiveBarcodes,
            onBarcode: onBarcode,
            onUnavailable: onUnavailable)
    }

    @MainActor
    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let handle: CameraHandle
        private let reportsLiveBarcodes: Bool
        private let onBarcode: (String) -> Void
        private let onUnavailable: () -> Void
        private var session: CameraSession?
        private var delivered = false

        init(
            handle: CameraHandle,
            reportsLiveBarcodes: Bool,
            onBarcode: @escaping (String) -> Void,
            onUnavailable: @escaping () -> Void
        ) {
            self.handle = handle
            self.reportsLiveBarcodes = reportsLiveBarcodes
            self.onBarcode = onBarcode
            self.onUnavailable = onUnavailable
            super.init()
        }

        func start(session: CameraSession, previewView: CameraPreviewView) {
            self.session = session
            installPinchRecognizer(on: previewView)
            Task {
                do {
                    try await session.start(metadataDelegate: self)
                    let stabilization = await session.previewStabilizationMode()
                    previewView.configureConnection(stabilization: stabilization)
                } catch {
                    onUnavailable()
                }
            }
        }

        func stop() {
            let session = session
            Task { await session?.stop() }
        }

        nonisolated func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            let payloads = metadataObjects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
            MainActor.assumeIsolated {
                self.deliver(payloads)
            }
        }

        private func deliver(_ payloads: [String]) {
            guard reportsLiveBarcodes, !delivered,
                  let payload = payloads.first(where: { BarcodeValidator.isValid($0) })
            else { return }
            delivered = true
            stop()
            onBarcode(payload)
        }

        private func installPinchRecognizer(on view: UIView) {
            let recognizer = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            view.addGestureRecognizer(recognizer)
        }

        @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            switch recognizer.state {
            case .began:
                handle.beginZoom()
            case .changed:
                handle.zoom(by: recognizer.scale)
            default:
                break
            }
        }
    }
}
