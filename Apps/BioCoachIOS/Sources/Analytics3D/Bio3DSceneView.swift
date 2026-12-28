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
        } else if context.coordinator.selection != inspected?.id {
            highlight(
                context.coordinator.selection,
                selected: false,
                in: view,
                coordinator: context.coordinator
            )
            highlight(inspected?.id, selected: true, in: view, coordinator: context.coordinator)
        }
        context.coordinator.selection = inspected?.id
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

    private func highlight(_ id: String?, selected: Bool, in view: SCNView, coordinator: Coordinator) {
        guard let id, let node = view.scene?.rootNode.childNode(withName: id, recursively: false) else {
            return
        }
        let bar = coordinator.barLookup[id]
        guard let tag = bar?.pillarTag ?? coordinator.scatterLookup[id]?.pillarTag else { return }
        node.geometry?.materials = [Bio3DSceneBuilder.makePBRMaterial(
            color: UIColor(Bio3DSceneBuilder.color(for: tag)),
            intensity: bar?.intensity ?? 0.85,
            selected: selected
        )]
        if let sphere = node.geometry as? SCNSphere {
            sphere.radius = selected ? 0.20 : 0.14
        }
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
        var selection: String?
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
