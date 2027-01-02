#if os(iOS)
    import AVFoundation

    /// Owns the capture session and its queue, because starting the camera blocks for up to a second.
    final class BarcodeCaptureRunner:
        // SAFETY: Session, device and hasStarted stay on `queue`; preview stays alive until stop finishes.
        @unchecked Sendable
    {
        let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "io.github.vladyslawwww.spindle.barcode")
        private var device: AVCaptureDevice?
        private var hasStarted = false

        /// Adds the camera the first time. Nil when there is none.
        func configure(reader: BarcodeMetadataReader) async -> AVCaptureDevice? {
            await withCheckedContinuation { done in
                queue.async { [self] in done.resume(returning: configured(reader: reader)) }
            }
        }

        private func configured(reader: BarcodeMetadataReader) -> AVCaptureDevice? {
            if let device {
                return device
            }
            guard let camera = Self.bestCamera() else { return nil }
            let input: AVCaptureDeviceInput
            do {
                input = try AVCaptureDeviceInput(device: camera)
            } catch {
                return nil
            }
            let output = AVCaptureMetadataOutput()
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            guard session.canAddInput(input), session.canAddOutput(output) else { return nil }
            session.addInput(input)
            session.addOutput(output)
            output.setMetadataObjectsDelegate(reader, queue: .main)
            let wanted = Set(BarcodeMetadataReader.symbologies.keys)
            output.metadataObjectTypes = output.availableMetadataObjectTypes.filter(wanted.contains)
            Self.prepareForCloseObjects(camera)
            device = camera
            return camera
        }

        func start(
            keeping owner: any AnyObject & Sendable,
            whenDone: @escaping @MainActor @Sendable (BarcodeCaptureState) -> Void
        ) {
            queue.async { [self] in
                hasStarted = true
                if !session.isRunning {
                    session.startRunning()
                }
                let state: BarcodeCaptureState = if session.isInterrupted {
                    .interrupted
                } else {
                    session.isRunning ? .running : .unavailable
                }
                Task { @MainActor in
                    _ = owner
                    whenDone(state)
                }
            }
        }

        func stop(keeping owner: any AnyObject & Sendable) {
            queue.async { [self] in
                // Also when not running after a start: an interrupted start would otherwise resume later.
                if hasStarted || session.isRunning {
                    hasStarted = false
                    session.stopRunning()
                }
                Task { @MainActor in _ = owner }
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
    final class BarcodeMetadataReader: NSObject,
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
