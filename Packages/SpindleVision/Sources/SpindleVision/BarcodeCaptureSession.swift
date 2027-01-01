#if os(iOS)
    import AVFoundation
    public import QuartzCore

    public enum BarcodeCaptureError: Error, Equatable {
        case cameraDenied
        case cameraUnavailable
    }

    /// Live camera that reads product barcodes. Frames stay in memory and are never saved.
    @MainActor
    public final class BarcodeCaptureSession {
        /// Shows what the camera sees.
        public var previewLayer: CALayer {
            videoLayer
        }

        private let videoLayer = AVCaptureVideoPreviewLayer()
        private let reader = BarcodeMetadataReader()
        private let runner = CaptureRunner()
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var rotationObservation: NSKeyValueObservation?

        public init() {
            videoLayer.videoGravity = .resizeAspectFill
        }

        /// Asks for camera access if needed, then calls `onBarcodes` for every frame that shows a product
        /// code.
        public func start(onBarcodes: @escaping @MainActor ([ScannedBarcode]) -> Void) async throws {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                throw BarcodeCaptureError.cameraDenied
            }
            // The user may have left while the permission prompt was up.
            try Task.checkCancellation()
            reader.onBarcodes = onBarcodes
            let device = try runner.configure(reader: reader)
            videoLayer.session = runner.session
            followRotation(of: device)
            runner.start()
        }

        public func stop() {
            reader.onBarcodes = nil
            rotationObservation = nil
            rotation = nil
            runner.stop()
        }

        private func followRotation(of device: AVCaptureDevice) {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: videoLayer)
            rotation = coordinator
            rotationObservation = coordinator.observe(
                \.videoRotationAngleForHorizonLevelPreview,
                options: [.initial, .new]
            ) { [weak self] coordinator, _ in
                let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                Task { @MainActor in self?.turnPreview(to: angle) }
            }
        }

        private func turnPreview(to angle: CGFloat) {
            guard let connection = videoLayer.connection, connection.isVideoRotationAngleSupported(angle)
            else { return }
            connection.videoRotationAngle = angle
        }
    }

    /// Owns the capture session and its queue, because starting the camera blocks for up to a second.
    private final class CaptureRunner:
        // SAFETY: Configured on the main actor before start, then used only on `queue`.
        @unchecked Sendable
    {
        let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "io.github.vladyslawwww.spindle.barcode")
        private var device: AVCaptureDevice?

        @MainActor
        func configure(reader: BarcodeMetadataReader) throws -> AVCaptureDevice {
            if let device {
                return device
            }
            guard let camera = Self.bestCamera() else { throw BarcodeCaptureError.cameraUnavailable }
            let input = try AVCaptureDeviceInput(device: camera)
            let output = AVCaptureMetadataOutput()
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            guard session.canAddInput(input), session.canAddOutput(output) else {
                throw BarcodeCaptureError.cameraUnavailable
            }
            session.addInput(input)
            session.addOutput(output)
            output.setMetadataObjectsDelegate(reader, queue: .main)
            let wanted = Set(BarcodeMetadataReader.symbologies.keys)
            output.metadataObjectTypes = output.availableMetadataObjectTypes.filter(wanted.contains)
            Self.prepareForCloseObjects(camera)
            device = camera
            return camera
        }

        func start() {
            queue.async { [self] in
                if !session.isRunning {
                    session.startRunning()
                }
            }
        }

        func stop() {
            queue.async { [self] in
                if session.isRunning {
                    session.stopRunning()
                }
            }
        }

        /// Cameras with an ultra-wide lens switch to it by themselves when a product is too close for the
        /// main one.
        private static func bestCamera() -> AVCaptureDevice? {
            AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
                mediaType: .video,
                position: .back
            ).devices.first
        }

        private static func prepareForCloseObjects(_ camera: AVCaptureDevice) {
            do {
                try camera.lockForConfiguration()
            } catch {
                return // Default focus and zoom still read most codes.
            }
            defer { camera.unlockForConfiguration() }
            if camera.isAutoFocusRangeRestrictionSupported {
                camera.autoFocusRangeRestriction = .near
            }
            if let mainLens = camera.virtualDeviceSwitchOverVideoZoomFactors.first {
                camera.videoZoomFactor = CGFloat(mainLens.doubleValue)
            }
        }
    }

    /// Main actor only, which holds because the output is given the main queue.
    @MainActor
    private final class BarcodeMetadataReader: NSObject,
        @preconcurrency AVCaptureMetadataOutputObjectsDelegate
    {
        nonisolated static let symbologies: [AVMetadataObject.ObjectType: ScannedBarcode.Symbology] = [
            .ean13: .ean13, .ean8: .ean8, .upce: .upcE,
        ]

        var onBarcodes: (@MainActor ([ScannedBarcode]) -> Void)?

        func metadataOutput(
            _: AVCaptureMetadataOutput,
            didOutput objects: [AVMetadataObject],
            from _: AVCaptureConnection
        ) {
            let codes = objects.compactMap { object -> ScannedBarcode? in
                guard
                    let code = object as? AVMetadataMachineReadableCodeObject,
                    let payload = code.stringValue,
                    let symbology = Self.symbologies[code.type]
                else { return nil }
                return ScannedBarcode(payload: payload, symbology: symbology)
            }
            guard !codes.isEmpty else { return }
            onBarcodes?(codes)
        }
    }
#endif
