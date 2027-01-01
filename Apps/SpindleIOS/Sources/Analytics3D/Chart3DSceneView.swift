import SceneKit
import SpindleAnalytics
import SwiftUI

/// Interactive GPU-accelerated SceneKit viewport with orbit/zoom and tap-to-inspect hit testing.
struct Chart3DSceneView: UIViewRepresentable {
    let report: HistoricalAnalyticsLensReport
    let mode: Chart3DVisualMode
    let isolatedRow: Int?
    @Binding var inspected: Chart3DInspectedPoint?
    let resetToken: Int
    let isDark: Bool
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = !reduceMotion
        view.defaultCameraController.maximumVerticalAngle = 82
        view.defaultCameraController.minimumVerticalAngle = 12
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        view.backgroundColor = UIColor(SpindlePalette.surfaceSunken)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        view.addGestureRecognizer(tap)
        rebuildScene(in: view, coordinator: context.coordinator)
        context.coordinator.lastSignature = signature
        context.coordinator.lastSelectedID = inspected?.id
        return view
    }

    private var signature: SceneSignature {
        SceneSignature(
            lens: report.lens,
            range: report.range,
            mode: mode,
            isolatedRow: isolatedRow,
            bars: report.bars,
            scatterPoints: report.scatterPoints,
            isDark: isDark,
            reduceMotion: reduceMotion
        )
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.parent = self
        view.defaultCameraController.inertiaEnabled = !reduceMotion
        if context.coordinator.lastSignature != signature {
            rebuildScene(in: view, coordinator: context.coordinator)
            context.coordinator.lastSignature = signature
            context.coordinator.lastSelectedID = inspected?.id
        } else if context.coordinator.lastSelectedID != inspected?.id {
            if let scene = view.scene {
                Chart3DSceneBuilder.updateSelection(
                    in: scene,
                    previousID: context.coordinator.lastSelectedID,
                    selectedID: inspected?.id,
                    barLookup: context.coordinator.barLookup,
                    scatterLookup: context.coordinator.scatterLookup
                )
            }
            context.coordinator.lastSelectedID = inspected?.id
        }
        if context.coordinator.lastResetToken != resetToken {
            context.coordinator.lastResetToken = resetToken
            resetCamera(in: view)
        }
    }

    private func rebuildScene(in view: SCNView, coordinator: Coordinator) {
        let scene = Chart3DSceneBuilder.makeScene(
            report: report,
            mode: mode,
            selection: (isolatedRow, inspected?.id),
            isDark: isDark,
            reduceMotion: reduceMotion
        )
        view.scene = scene
        if let cameraNode = scene.rootNode.childNode(withName: "mainCamera", recursively: false) {
            view.pointOfView = cameraNode
        }
        coordinator.barLookup = Dictionary(uniqueKeysWithValues: report.bars.map { ($0.id, $0) })
        coordinator.scatterLookup = Dictionary(uniqueKeysWithValues: report.scatterPoints.map { ($0.id, $0) })
    }

    private func resetCamera(in view: SCNView) {
        guard let pov = view.pointOfView else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = reduceMotion ? 0 : 0.35
        pov.position = Chart3DSceneBuilder.defaultCameraPosition
        pov.look(at: Chart3DSceneBuilder.defaultLookTarget)
        SCNTransaction.commit()
    }

    struct SceneSignature: Equatable {
        let lens: AnalyticsLens
        let range: AnalyticsTimeRange
        let mode: Chart3DVisualMode
        let isolatedRow: Int?
        let bars: [SurfaceBarPoint]
        let scatterPoints: [ScatterPoint3D]
        let isDark: Bool
        let reduceMotion: Bool
    }
}
