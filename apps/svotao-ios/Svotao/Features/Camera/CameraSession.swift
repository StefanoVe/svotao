import AVFoundation
import CoreMedia

enum CameraError: Error {
    case unavailable
}

actor CameraSession {
    nonisolated(unsafe) let session = AVCaptureSession()

    private let queue = DispatchSerialQueue(label: "svotao.camera.session")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private static let backCameraTypes: [AVCaptureDevice.DeviceType] = [
        .builtInTripleCamera,
        .builtInDualWideCamera,
        .builtInDualCamera,
        .builtInWideAngleCamera,
    ]
    private static let barcodeTypes: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .itf14]
    private static let photoWidthLimit: Int32 = 4032
    private static let maxZoomMultiple: CGFloat = 8

    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var initialZoomFactor: CGFloat = 1
    private var zoomAtGestureStart: CGFloat = 1
    private var isConfigured = false
    private var isClosed = false
    private var runtimeErrorTask: Task<Void, Never>?
    private var captureDelegates: [Int64: PhotoCaptureDelegate] = [:]

    static var isAvailable: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .authorized && makeBackCamera() != nil
    }

    func start(metadataDelegate: any AVCaptureMetadataOutputObjectsDelegate & Sendable) throws {
        guard !isClosed, !session.isRunning else { return }
        if !isConfigured {
            try configure(metadataDelegate: metadataDelegate)
            isConfigured = true
        }
        session.startRunning()
        observeRuntimeErrors()
    }

    func stop() {
        isClosed = true
        runtimeErrorTask?.cancel()
        runtimeErrorTask = nil
        if session.isRunning { session.stopRunning() }
    }

    func previewStabilizationMode() -> AVCaptureVideoStabilizationMode {
        guard let device, device.activeFormat.isVideoStabilizationModeSupported(.previewOptimized) else {
            return .standard
        }
        return .previewOptimized
    }

    func capturePhoto() async throws -> Data {
        guard session.isRunning else { throw CameraError.unavailable }
        let settings = makePhotoSettings()
        defer { captureDelegates[settings.uniqueID] = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let delegate = PhotoCaptureDelegate(continuation: continuation)
            captureDelegates[settings.uniqueID] = delegate
            photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    func beginZoom() {
        zoomAtGestureStart = device?.videoZoomFactor ?? 1
    }

    func zoom(by scale: CGFloat) {
        guard let device else { return }
        let upperLimit = min(device.maxAvailableVideoZoomFactor, initialZoomFactor * Self.maxZoomMultiple)
        let target = min(max(zoomAtGestureStart * scale, device.minAvailableVideoZoomFactor), upperLimit)
        try? withLockedDevice(device) { $0.videoZoomFactor = target }
    }

    private func configure(metadataDelegate: any AVCaptureMetadataOutputObjectsDelegate & Sendable) throws {
        try configureGraph(metadataDelegate: metadataDelegate)
        guard let device else { throw CameraError.unavailable }
        try tuneDevice(device)
        configurePhotoOutput(for: device)
    }

    private func configureGraph(metadataDelegate: any AVCaptureMetadataOutputObjectsDelegate & Sendable) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = preferredPreset()
        let camera = try Self.requireBackCamera()
        try add(AVCaptureDeviceInput(device: camera))
        try add(photoOutput)
        try addBarcodeOutput(delegate: metadataDelegate)
        device = camera
        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        initialZoomFactor = Self.initialZoomFactor(for: camera)
    }

    private func preferredPreset() -> AVCaptureSession.Preset {
        session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
    }

    private func add(_ input: AVCaptureInput) throws {
        guard session.canAddInput(input) else { throw CameraError.unavailable }
        session.addInput(input)
    }

    private func add(_ output: AVCaptureOutput) throws {
        guard session.canAddOutput(output) else { throw CameraError.unavailable }
        session.addOutput(output)
    }

    private func addBarcodeOutput(delegate: any AVCaptureMetadataOutputObjectsDelegate & Sendable) throws {
        let metadata = AVCaptureMetadataOutput()
        try add(metadata)
        metadata.setMetadataObjectsDelegate(delegate, queue: .main)
        metadata.metadataObjectTypes = Self.barcodeTypes.filter { metadata.availableMetadataObjectTypes.contains($0) }
    }

    private func tuneDevice(_ device: AVCaptureDevice) throws {
        try withLockedDevice(device) { tuned in
            if tuned.activeFormat.isAutoVideoFrameRateSupported {
                tuned.isAutoVideoFrameRateEnabled = false
            }
            if Self.supportsThirtyFramesPerSecond(tuned.activeFormat) {
                let thirtyFPS = CMTime(value: 1, timescale: 30)
                tuned.activeVideoMinFrameDuration = thirtyFPS
                tuned.activeVideoMaxFrameDuration = thirtyFPS
            }
            if tuned.isFocusModeSupported(.continuousAutoFocus) {
                tuned.focusMode = .continuousAutoFocus
            }
            if tuned.isExposureModeSupported(.continuousAutoExposure) {
                tuned.exposureMode = .continuousAutoExposure
            }
            tuned.videoZoomFactor = initialZoomFactor
        }
    }

    private func withLockedDevice(_ device: AVCaptureDevice, _ change: (AVCaptureDevice) -> Void) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        change(device)
    }

    private func configurePhotoOutput(for device: AVCaptureDevice) {
        if let dimensions = Self.largestPhotoDimensions(in: device.activeFormat.supportedMaxPhotoDimensions) {
            photoOutput.maxPhotoDimensions = dimensions
        }
        photoOutput.maxPhotoQualityPrioritization = .balanced
    }

    private func makePhotoSettings() -> AVCapturePhotoSettings {
        let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        settings.photoQualityPrioritization = .balanced
        applyHorizonRotation()
        return settings
    }

    private func applyHorizonRotation() {
        guard let connection = photoOutput.connection(with: .video),
              let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
              connection.isVideoRotationAngleSupported(angle)
        else { return }
        connection.videoRotationAngle = angle
    }

    private func observeRuntimeErrors() {
        runtimeErrorTask = Task {
            for await notification in NotificationCenter.default.notifications(
                named: AVCaptureSession.runtimeErrorNotification
            ) {
                guard let failed = notification.object as? AVCaptureSession, failed === session else { continue }
                restartAfterRuntimeError()
            }
        }
    }

    private func restartAfterRuntimeError() {
        guard !isClosed else { return }
        session.startRunning()
    }

    private static func requireBackCamera() throws -> AVCaptureDevice {
        guard let camera = makeBackCamera() else { throw CameraError.unavailable }
        return camera
    }

    private static func makeBackCamera() -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: backCameraTypes,
            mediaType: .video,
            position: .back)
        for type in backCameraTypes {
            if let camera = discovery.devices.first(where: { $0.deviceType == type }) {
                return camera
            }
        }
        return nil
    }

    private static func initialZoomFactor(for device: AVCaptureDevice) -> CGFloat {
        guard device.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }),
              let switchOver = device.virtualDeviceSwitchOverVideoZoomFactors.first
        else { return 1 }
        return CGFloat(truncating: switchOver)
    }

    private static func supportsThirtyFramesPerSecond(_ format: AVCaptureDevice.Format) -> Bool {
        format.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 30 && 30 <= $0.maxFrameRate }
    }

    private static func largestPhotoDimensions(in options: [CMVideoDimensions]) -> CMVideoDimensions? {
        let fitting = options.filter { $0.width <= photoWidthLimit }
        return fitting.max(by: isSmaller) ?? options.min(by: isSmaller)
    }

    private static func isSmaller(_ lhs: CMVideoDimensions, _ rhs: CMVideoDimensions) -> Bool {
        Int64(lhs.width) * Int64(lhs.height) < Int64(rhs.width) * Int64(rhs.height)
    }
}

final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let continuation: CheckedContinuation<Data, Error>
    private var photoData: Data?
    private var captureError: Error?
    private var hasFinished = false

    init(continuation: CheckedContinuation<Data, Error>) {
        self.continuation = continuation
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            captureError = error
        } else {
            photoData = photo.fileDataRepresentation()
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if let failure = error ?? captureError {
            finish(.failure(failure))
        } else if let photoData {
            finish(.success(photoData))
        } else {
            finish(.failure(CameraError.unavailable))
        }
    }

    private func finish(_ result: Result<Data, Error>) {
        guard !hasFinished else { return }
        hasFinished = true
        continuation.resume(with: result)
    }
}
