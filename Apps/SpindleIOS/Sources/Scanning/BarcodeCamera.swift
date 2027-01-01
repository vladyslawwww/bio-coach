import SpindleVision
import SwiftUI

/// Live barcode viewfinder for the caller to size and place. It keeps scanning until it leaves the screen,
/// reports each
/// product once while it stays in view, and explains itself when there is no camera.
struct BarcodeCamera: View {
    /// Stops reports while the caller asks about the last product. The picture stays live.
    @Binding var isPaused: Bool
    let onBarcode: (ScannedBarcode) -> Void

    @State private var model = BarcodeCameraModel()
    @State private var attempt = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.spindleSensorySafe) private var sensorySafe

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SpindlePalette.surfaceSunken)
            .clipShape(.rect(cornerRadius: SpindleRadius.card))
            .sensoryFeedback(trigger: model.reportCount) { _, _ in sensorySafe ? nil : .success }
            .task(id: attempt) {
                model.isPaused = isPaused
                await model.run(onBarcode: onBarcode)
            }
            .onChange(of: isPaused) { model.isPaused = isPaused }
            .onDisappear { model.stop() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .starting, .live:
            BarcodePreview(layer: model.previewLayer)
                .accessibilityElement()
                .accessibilityLabel("Camera")
                .accessibilityValue(viewfinderStatus)
        case .interrupted:
            notice("Another app or a call is using the camera.") { EmptyView() }
        case .denied:
            notice("Spindle can't use the camera. Allow it in iOS settings to scan barcodes.") {
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open iOS settings") { openURL(settings) }
                        .buttonStyle(SpindleSecondaryButtonStyle())
                }
            }
        case .unavailable:
            notice("No camera is available right now.") {
                Button("Try again") { attempt += 1 }
                    .buttonStyle(SpindleSecondaryButtonStyle())
            }
        #if DEBUG
            case let .scripted(next):
                Button(next.map { "Scan \($0.digits)" } ?? "No more codes") { model.scanNextScripted() }
                    .buttonStyle(SpindleSecondaryButtonStyle())
                    .disabled(next == nil)
        #endif
        }
    }

    private var viewfinderStatus: LocalizedStringKey {
        if model.state == .starting {
            return "Starting"
        }
        return isPaused ? "Paused" : "Looking for a barcode"
    }

    private func notice(_ message: LocalizedStringKey, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: SpindleSpacing.sm) {
            Text(message)
                .font(.callout)
                .foregroundStyle(SpindlePalette.ink)
                .multilineTextAlignment(.center)
            action()
        }
        .padding(SpindleSpacing.md)
    }
}

/// Hosts the camera's layer and keeps it filling the view.
private struct BarcodePreview: UIViewRepresentable {
    let layer: CALayer

    func makeUIView(context _: Context) -> PreviewView {
        PreviewView(preview: layer)
    }

    func updateUIView(_: PreviewView, context _: Context) {}

    final class PreviewView: UIView {
        private let preview: CALayer

        init(preview: CALayer) {
            self.preview = preview
            super.init(frame: .zero)
            layer.addSublayer(preview)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            nil
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
        }
    }
}
