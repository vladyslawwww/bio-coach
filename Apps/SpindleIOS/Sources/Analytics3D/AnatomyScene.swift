import SceneKit
import SpindleAnalytics
import SpindleDomain
import SwiftUI

struct AnatomyScene: UIViewRepresentable {
    let snapshot: AnatomySnapshot
    let shapeTargets: [BodyMeasurementKind: Double]
    let backFacing: Bool
    let dark: Bool
    let reduceMotion: Bool
    @Binding var selection: MuscleGroup?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(SpindlePalette.surfaceSunken)
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.addGestureRecognizer(UITapGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.tap(_:))
        ))
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let previous = context.coordinator.parent
        context.coordinator.parent = self
        let rebuildScene = view.scene == nil || previous.dark != dark
        if rebuildScene {
            let scene = SCNScene()
            Chart3DSceneBuilder.addStudioLights(to: scene, isDark: dark)
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.usesOrthographicProjection = true
            camera.camera?.orthographicScale = 5.8
            camera.position = SCNVector3(0, 0, 12)
            scene.rootNode.addChildNode(camera)
            view.scene = scene
            view.pointOfView = camera
            view.defaultCameraController.target = SCNVector3Zero
        }
        if
            rebuildScene || previous.snapshot != snapshot || previous.shapeTargets != shapeTargets,
            let root = view.scene?.rootNode
        {
            root.childNode(withName: "figure", recursively: false)?.removeFromParentNode()
            root.addChildNode(AnatomyFigure(snapshot: snapshot, shapeTargets: shapeTargets).makeNode())
        }
        view.defaultCameraController.inertiaEnabled = !reduceMotion
        guard let figure = view.scene?.rootNode.childNode(withName: "figure", recursively: false)
        else { return }
        figure.eulerAngles.y = backFacing ? .pi : 0
        for node in figure.childNodes {
            guard let name = node.name, let group = MuscleGroup(rawValue: name) else { continue }
            let selected = selection == group
            let material = node.geometry?.firstMaterial
            material?.diffuse.contents = selected ? UIColor.systemYellow : group.anatomyTint
            material?.emission.contents = selected ? UIColor.systemYellow.withAlphaComponent(0.35) : UIColor
                .black
            material?.fillMode = selected && UIAccessibility.shouldDifferentiateWithoutColor ? .lines : .fill
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: AnatomyScene

        init(_ parent: AnatomyScene) {
            self.parent = parent
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let hits = view.hitTest(gesture.location(in: view), options: [
                .searchMode: SCNHitTestSearchMode.closest.rawValue,
            ])
            if let name = hits.first?.node.name, let group = MuscleGroup(rawValue: name) {
                parent.selection = group
            }
        }
    }
}
