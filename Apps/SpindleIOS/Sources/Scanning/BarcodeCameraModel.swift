import Foundation
import Observation
import QuartzCore
import SpindleVision

/// Runs the camera for one viewfinder and decides which codes to report.
@MainActor
@Observable
final class BarcodeCameraModel {
    enum State: Equatable {
        case starting
        case live
        case interrupted
        case denied
        case unavailable
        #if DEBUG
            /// Codes from the launch arguments stand in for the camera. Shows the next one.
            case scripted(ScannedBarcode?)
        #endif
    }

    private(set) var state: State = .starting
    private(set) var reportCount = 0
    var isPaused = false {
        didSet {
            if !isPaused {
                gate.reset()
            }
        }
    }

    var previewLayer: CALayer {
        session.previewLayer
    }

    @ObservationIgnored private let session = BarcodeCaptureSession()
    @ObservationIgnored private var gate = BarcodeGate()
    @ObservationIgnored private var onBarcode: ((ScannedBarcode) -> Void)?

    func run(onBarcode: @escaping (ScannedBarcode) -> Void) async {
        self.onBarcode = onBarcode
        #if DEBUG
            if !Self.didLoadScript {
                Self.didLoadScript = true
                Self.remainingScript = Self.scriptedCodes()
            }
            if let script = Self.remainingScript {
                state = .scripted(script.first)
                return
            }
        #endif
        state = .starting
        await session.start { [weak self] change in
            self?.state = switch change {
            case .running: .live
            case .interrupted: .interrupted
            case .denied: .denied
            case .unavailable: .unavailable
            }
        } onBarcodes: { [weak self] codes in
            self?.receive(codes)
        }
    }

    func stop() {
        session.stop()
        onBarcode = nil
    }

    private func receive(_ codes: [ScannedBarcode]) {
        guard !isPaused else { return }
        for code in gate.admit(codes, at: .now) {
            // The caller may pause after the first product in a frame.
            guard !isPaused else { return }
            reportCount += 1
            onBarcode?(code)
        }
    }

    #if DEBUG
        private static var remainingScript: [ScannedBarcode]?
        private static var didLoadScript = false

        /// `--spindle-barcodes 5901234123457,96385074` lets the simulator, which has no camera, scan.
        private static func scriptedCodes() -> [ScannedBarcode]? {
            let arguments = ProcessInfo.processInfo.arguments
            guard
                let flag = arguments.firstIndex(of: "--spindle-barcodes"),
                arguments.indices.contains(flag + 1)
            else { return nil }
            return arguments[flag + 1].split(separator: ",").compactMap { digits in
                ScannedBarcode(payload: String(digits), symbology: digits.count == 8 ? .ean8 : .ean13)
            }
        }

        func scanNextScripted() {
            guard !isPaused, var codes = Self.remainingScript, !codes.isEmpty else { return }
            let code = codes.removeFirst()
            Self.remainingScript = codes
            state = .scripted(codes.first)
            receive([code])
        }
    #endif
}
