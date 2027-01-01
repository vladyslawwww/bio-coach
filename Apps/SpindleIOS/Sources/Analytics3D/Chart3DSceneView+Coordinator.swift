import SceneKit
import SpindleAnalytics

extension Chart3DSceneView {
    @MainActor
    final class Coordinator: NSObject {
        var parent: Chart3DSceneView
        var lastSignature: SceneSignature?
        var lastSelectedID: String?
        var lastResetToken = 0
        var barLookup: [String: SurfaceBarPoint] = [:]
        var scatterLookup: [String: ScatterPoint3D] = [:]

        init(parent: Chart3DSceneView) {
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
                parent.inspected = Chart3DInspectedPoint(
                    id: bar.id,
                    headline: bar.headline,
                    detail: bar.detail,
                    pillarTag: bar.pillarTag
                )
            } else if let pt = scatterLookup[hitName] {
                parent.inspected = Chart3DInspectedPoint(
                    id: pt.id,
                    headline: pt.headline,
                    detail: pt.detail,
                    pillarTag: pt.pillarTag
                )
            }
        }
    }
}
