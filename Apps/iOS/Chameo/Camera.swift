import AVFoundation
import SwiftUI

enum CameraFailure: LocalizedError {
    case unavailable, interrupted, captureFailed

    var errorDescription: String? {
        switch self {
        case .unavailable: return String(localized: "The front camera is unavailable.")
        case .interrupted: return String(localized: "Camera interrupted. Return to Camera to try again.")
        case .captureFailed: return String(localized: "The camera could not take this photo.")
        }
    }
}

/// The queue owns session configuration, hardware access and the pending capture.
final class FrontCamera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Chameo.iPhone.capture")
    private let output = AVCapturePhotoOutput()
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var pending: CheckedContinuation<Data, Error>?
    private var photoData: Data?

    private var device: AVCaptureDevice? { (session.inputs.first as? AVCaptureDeviceInput)?.device }
    private var observation: NSKeyValueObservation?

    static var canSwitch: Bool {
        [.front, .back].allSatisfy { AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: $0) != nil }
    }
    private let analyzer = LiveFramingAnalyzer()
    private let video = AVCaptureVideoDataOutput()
    private let analysisQueue = DispatchQueue(label: "Chameo.iPhone.framing")
    func start(rear: Bool, guidance: Bool, onFrame: @escaping @Sendable (LiveFramingFrame) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    let position: AVCaptureDevice.Position = rear ? .back : .front
                    if self.device?.position != position {
                        try self.configure(position: position)
                    }
                    self.analysisQueue.async { self.analyzer.onFrame = onFrame; self.analyzer.setEnabled(guidance) }
                    if #available(iOS 26, *), let monitor = self.device?.smartFramingMonitor, !monitor.isMonitoring {
                        monitor.enabledFramings = monitor.supportedFramings.filter {
                            $0.aspectRatio == .ratio3x4 || $0.aspectRatio == .ratio4x3
                        }
                    }
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraFailure.interrupted }
                    if #available(iOS 26, *) { self.startAutomaticFraming() }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func configure(position: AVCaptureDevice.Position) throws {
        var smartCamera: AVCaptureDevice?
        if #available(iOS 26, *), position == .front,
           let ultraWide = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front),
           ultraWide.formats.contains(where: \.isSmartFramingSupported) {
            smartCamera = ultraWide
        }
        guard let camera = smartCamera ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
        else { throw CameraFailure.unavailable }
        let input = try AVCaptureDeviceInput(device: camera)
        stopMonitoring()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        for existing in session.inputs { session.removeInput(existing) }
        for existing in session.outputs { session.removeOutput(existing) }
        session.sessionPreset = .photo
        guard session.canAddInput(input) else { throw CameraFailure.unavailable }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            throw CameraFailure.unavailable
        }
        session.addOutput(output)
        let coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        if session.canAddOutput(video) {
            video.alwaysDiscardsLateVideoFrames = true
            session.addOutput(video)
            video.setSampleBufferDelegate(analyzer, queue: analysisQueue)
            if let connection = video.connection(with: .video), connection.isVideoRotationAngleSupported(coordinator.videoRotationAngleForHorizonLevelCapture) {
                Self.apply(connection, angle: coordinator.videoRotationAngleForHorizonLevelCapture, mirrored: false)
            }
        }
        if #available(iOS 26, *), smartCamera != nil, !camera.activeFormat.isSmartFramingSupported,
           let format = camera.formats.first(where: \.isSmartFramingSupported) {
            try camera.lockForConfiguration()
            camera.activeFormat = format
            camera.unlockForConfiguration()
        }
        rotation = coordinator
    }

    @available(iOS 26, *)
    private func startAutomaticFraming() {
        guard let device, device.position == .front, let monitor = device.smartFramingMonitor,
              !monitor.enabledFramings.isEmpty, !monitor.isMonitoring else { return }
        observation = monitor.observe(\.recommendedFraming, options: [.new]) { [weak self] _, _ in
            guard let self else { return }
            self.queue.async {
                guard self.device === device, monitor.isMonitoring, let framing = monitor.recommendedFraming,
                      device.activeFormat.supportedDynamicAspectRatios.contains(framing.aspectRatio),
                      (try? device.lockForConfiguration()) != nil else { return }
                defer { device.unlockForConfiguration() }
                if device.dynamicAspectRatio != framing.aspectRatio {
                    device.setDynamicAspectRatio(framing.aspectRatio, completionHandler: nil)
                }
                self.zoom(device, to: CGFloat(framing.zoomFactor))
            }
        }
        do {
            try monitor.startMonitoring()
        } catch {
            stopMonitoring()
        }
    }

    private func zoom(_ device: AVCaptureDevice, to factor: CGFloat) {
        let target = min(max(factor, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        device.ramp(toVideoZoomFactor: target, withRate: 4)
    }

    private func stopMonitoring() {
        observation?.invalidate()
        observation = nil
        if #available(iOS 26, *), let monitor = device?.smartFramingMonitor, monitor.isMonitoring {
            monitor.stopMonitoring()
        }
    }

    func stop() {
        queue.async {
            self.stopMonitoring()
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func capture() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.pending == nil,
                      let rotation = self.rotation, let connection = self.output.connection(with: .video)
                else { return continuation.resume(throwing: CameraFailure.interrupted) }
                Self.apply(connection, angle: rotation.videoRotationAngleForHorizonLevelCapture, mirrored: false)
                self.pending = continuation
                self.photoData = nil
                let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    static func apply(_ connection: AVCaptureConnection, angle: CGFloat, mirrored: Bool) {
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { self.photoData = data }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        queue.async {
            if let error { self.pending?.resume(throwing: error) }
            else if let data = self.photoData { self.pending?.resume(returning: data) }
            else { self.pending?.resume(throwing: CameraFailure.captureFailed) }
            self.pending = nil
            self.photoData = nil
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        func attach(_ session: AVCaptureSession) {
            preview.session = session
            preview.videoGravity = .resizeAspectFill
            guard let input = session.inputs.first as? AVCaptureDeviceInput else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: input.device, previewLayer: preview)
            rotation = coordinator
            observation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
                [weak self] coordinator, _ in
                // AVFoundation delivers preview angle changes on the main queue.
                guard let connection = self?.preview.connection else { return }
                FrontCamera.apply(connection, angle: coordinator.videoRotationAngleForHorizonLevelPreview, mirrored: input.device.position == .front)
            }
        }
    }

    let session: AVCaptureSession
    func makeUIView(context: Context) -> Surface {
        let surface = Surface()
        surface.attach(session)
        return surface
    }
    func updateUIView(_ surface: Surface, context: Context) {}
}
