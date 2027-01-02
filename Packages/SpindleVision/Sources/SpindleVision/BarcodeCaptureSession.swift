#if os(iOS)
    import AVFoundation
    public import QuartzCore

    /// What the camera is doing. Interruptions end by themselves.
    public enum BarcodeCaptureState: Equatable, Sendable {
        case running
        /// Another app or a call has the camera.
        case interrupted
        case denied
        case unavailable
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
        private let runner = BarcodeCaptureRunner()
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var rotationObservation: NSKeyValueObservation?
        private var observers: [any NSObjectProtocol] = []
        private var onState: (@MainActor (BarcodeCaptureState) -> Void)?
        /// Changes on every start and stop, so a start that waited for permission knows it is out of date.
        private var currentStart = UUID()
        /// One automatic restart for each start. After that the user decides.
        private var canRecover = false

        public init() {
            videoLayer.videoGravity = .resizeAspectFill
        }

        /// Asks for camera access if needed, then calls `onBarcodes` for every frame that shows a product
        /// code.
        public func start(
            onState: @escaping @MainActor (BarcodeCaptureState) -> Void,
            onBarcodes: @escaping @MainActor ([ScannedBarcode]) -> Void
        ) async {
            stop()
            let thisStart = currentStart
            let isAllowed = await CameraAccess.request()
            guard thisStart == currentStart, !Task.isCancelled else { return }
            guard isAllowed else { return onState(.denied) }
            let device = await runner.configure(reader: reader)
            guard thisStart == currentStart, !Task.isCancelled else { return }
            guard let device else { return onState(.unavailable) }
            if videoLayer.session == nil {
                videoLayer.session = runner.session
            }
            self.onState = onState
            reader.onBarcodes = onBarcodes
            canRecover = true
            followRotation(of: device)
            observe()
            startRunning()
        }

        public func stop() {
            currentStart = UUID()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            onState = nil
            reader.onBarcodes = nil
            rotationObservation = nil
            rotation = nil
            runner.stop(keeping: self)
        }

        private func startRunning() {
            let thisStart = currentStart
            runner.start(keeping: self) { [weak self] state in
                guard let self, thisStart == currentStart else { return }
                onState?(state)
            }
        }

        private func observe() {
            on(AVCaptureSession.didStartRunningNotification) { session, _ in session.onState?(.running) }
            on(AVCaptureSession.interruptionEndedNotification) { session, _ in session.startRunning() }
            on(AVCaptureSession.wasInterruptedNotification) { session, _ in session.onState?(.interrupted) }
            on(AVCaptureSession.runtimeErrorNotification) { session, error in
                // Only a reset is worth starting again. Any other error would repeat.
                if error == .mediaServicesWereReset, session.canRecover {
                    session.canRecover = false
                    session.startRunning()
                } else {
                    session.onState?(.unavailable)
                }
            }
        }

        private func on(
            _ name: Notification.Name,
            then act: @escaping @MainActor (BarcodeCaptureSession, AVError.Code?) -> Void
        ) {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: runner.session, queue: .main
            ) { [weak self] note in
                let error = (note.userInfo?[AVCaptureSessionErrorKey] as? AVError)?.code
                MainActor.assumeIsolated {
                    if let self {
                        act(self, error)
                    }
                }
            })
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
#endif
