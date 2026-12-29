import BioCoachAnalytics
import SceneKit
import SwiftUI

/// Interactive GPU-accelerated SceneKit viewport with orbit/zoom and tap-to-inspect hit testing.
struct Bio3DSceneView: UIViewRepresentable {
    let report: HistoricalAnalyticsLensReport
    let mode: Bio3DVisualMode
    @Binding var inspected: Bio3DInspectedPoint?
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
        view.backgroundColor = UIColor(BioColor.surfaceSunken)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        view.addGestureRecognizer(tap)
        rebuildScene(in: view, coordinator: context.coordinator)
        context.coordinator.lastSignature = SceneSignature(
            lens: report.lens,
            range: report.range,
            mode: mode,
            bars: report.bars,
            scatterPoints: report.scatterPoints,
            isDark: isDark,
            reduceMotion: reduceMotion
        )
        context.coordinator.lastSelectedID = inspected?.id
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.parent = self
        view.defaultCameraController.inertiaEnabled = !reduceMotion
        let signature = SceneSignature(
            lens: report.lens,
            range: report.range,
            mode: mode,
            bars: report.bars,
            scatterPoints: report.scatterPoints,
            isDark: isDark,
            reduceMotion: reduceMotion
        )
        if context.coordinator.lastSignature != signature {
            rebuildScene(in: view, coordinator: context.coordinator)
            context.coordinator.lastSignature = signature
            context.coordinator.lastSelectedID = inspected?.id
        } else if context.coordinator.lastSelectedID != inspected?.id {
            if let scene = view.scene {
                Bio3DSceneBuilder.updateSelection(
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
        let scene = Bio3DSceneBuilder.makeScene(
            report: report,
            mode: mode,
            selectedID: inspected?.id,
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
        pov.position = Bio3DSceneBuilder.defaultCameraPosition
        pov.look(at: Bio3DSceneBuilder.defaultLookTarget)
        SCNTransaction.commit()
    }

    fileprivate struct SceneSignature: Equatable {
        let lens: AnalyticsLens
        let range: AnalyticsTimeRange
        let mode: Bio3DVisualMode
        let bars: [SurfaceBarPoint]
        let scatterPoints: [ScatterPoint3D]
        let isDark: Bool
        let reduceMotion: Bool
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: Bio3DSceneView
        fileprivate var lastSignature: SceneSignature?
        var lastSelectedID: String?
        var lastResetToken = 0
        var barLookup: [String: SurfaceBarPoint] = [:]
        var scatterLookup: [String: ScatterPoint3D] = [:]

        init(parent: Bio3DSceneView) {
            self.parent = parent
        }

        @objc
        func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView else { return }
            let location = gesture.location(in: scnView)
            let hits = scnView.hitTest(
                location,
                options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]
            )
            guard let hitName = hits.first?.node.name else {
                parent.inspected = nil
                return
            }
            if let bar = barLookup[hitName] {
                parent.inspected = Bio3DInspectedPoint(
                    id: bar.id,
                    headline: bar.headline,
                    detail: bar.detail,
                    pillarTag: bar.pillarTag
                )
            } else if let pt = scatterLookup[hitName] {
                parent.inspected = Bio3DInspectedPoint(
                    id: pt.id,
                    headline: pt.headline,
                    detail: pt.detail,
                    pillarTag: pt.pillarTag
                )
            }
        }
    }
}
