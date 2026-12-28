import BioCoachAnalytics
import BioCoachDomain
import SceneKit
import SwiftUI

struct AnatomyScene: UIViewRepresentable {
    let snapshot: AnatomySnapshot
    let backFacing: Bool
    let dark: Bool
    let reduceMotion: Bool
    @Binding var selection: MuscleGroup?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(BioColor.surfaceSunken)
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
        if view.scene == nil || previous.dark != dark || previous.snapshot != snapshot {
            let scene = SCNScene()
            Bio3DSceneBuilder.addStudioLights(to: scene, isDark: dark)
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.usesOrthographicProjection = true
            camera.camera?.orthographicScale = 5.8
            camera.position = SCNVector3(0, 0, 12)
            scene.rootNode.addChildNode(camera)
            scene.rootNode.addChildNode(AnatomyFigure(snapshot: snapshot).makeNode())
            view.scene = scene
            view.pointOfView = camera
            view.defaultCameraController.target = SCNVector3Zero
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

/// Mirrored volumes in figure coordinates. Scale tape readings relative to the neutral silhouette.
@MainActor
private struct AnatomyFigure {
    let snapshot: AnatomySnapshot
    private let root = SCNNode()

    private func proportion(_ kind: BodyMeasurementKind, baseline: Double) -> Float {
        guard let reading = snapshot.readings.first(where: { $0.kind == kind }) else { return 1 }
        let height = snapshot.readings.first(where: { $0.kind == .height })?.value ?? 175
        return Float(min(1.15, max(0.85, reading.value / baseline * 175 / height)))
    }

    func makeNode() -> SCNNode {
        root.name = "figure"
        let bodyFatContour = Float(min(1.12, snapshot.illustrativeBodyFatContourMultiplier ?? 1))
        let chest = proportion(.chest, baseline: 96)
        let waist = proportion(.waist, baseline: 82)
        let hips = proportion(.hip, baseline: 98)
        let neck = proportion(.neck, baseline: 37)
        volume(nil, [0, 3.48, 0], [0.39, 0.53, 0.43])
        volume(nil, [0, 3.26, 0.09], [0.32, 0.36, 0.36])
        volume(nil, [0, 2.92, 0], [0.24 * neck, 0.45, 0.24 * neck])
        volume(nil, [0, 2.05, 0], [0.91 * chest * bodyFatContour, 0.82, 0.43 * chest * bodyFatContour])
        volume(nil, [0, 1.14, 0], [0.64 * waist * bodyFatContour, 0.98, 0.38 * waist * bodyFatContour])
        volume(nil, [0, 0.42, 0], [0.76 * hips * bodyFatContour, 0.59, 0.46 * hips * bodyFatContour])
        for side: Float in [-1, 1] {
            volume(.chest, [side * 0.39 * chest, 2.22, 0.32 * chest], [0.43 * chest, 0.35, 0.2])
            volume(.upperBack, [side * 0.33, 2.38, -0.3 * chest], [0.43, 0.46, 0.19], -side * 0.55)
            volume(.backLats, [side * 0.5 * chest, 1.86, -0.22 * chest], [0.33, 0.73, 0.22], -side * 0.3)
            for row in 0 ..< 4 {
                volume(.abs, [side * 0.17, 1.69 - Float(row) * 0.29, 0.34 * waist], [0.18, 0.16, 0.12])
            }
            arm(side, chest: chest)
            leg(side, hips: hips)
        }
        return root
    }

    private func arm(_ side: Float, chest: Float) {
        let arm = proportion(.biceps, baseline: 32)
        let shoulder = side * (0.46 + 0.5 * chest)
        volume(.sideDelts, [shoulder, 2.36, 0], [0.31, 0.38, 0.33], side * 0.26)
        volume(.frontDelts, [shoulder, 2.33, 0.23], [0.23, 0.31, 0.17], side * 0.35)
        volume(.rearDelts, [shoulder, 2.33, -0.23], [0.23, 0.31, 0.17], side * 0.35)
        volume(.biceps, [side * 1.18, 1.7, 0.11], [0.21 * arm, 0.59, 0.18 * arm], side * 0.28)
        volume(.triceps, [side * 1.18, 1.69, -0.11], [0.22 * arm, 0.65, 0.19 * arm], side * 0.28)
        volume(nil, [side * 1.33, 1.14, 0], [0.18, 0.2, 0.19])
        volume(.forearms, [side * 1.49, 0.66, 0], [0.17, 0.61, 0.2], side * 0.31)
        volume(nil, [side * 1.7, -0.1, 0], [0.14, 0.34, 0.18], side * 0.21)
    }

    private func leg(_ side: Float, hips: Float) {
        volume(.glutes, [side * 0.36 * hips, 0.28, -0.31], [0.4 * hips, 0.5, 0.3])
        volume(.quads, [side * 0.43, -0.65, 0.13], [0.37, 1.13, 0.36], side * 0.04)
        volume(.hamstrings, [side * 0.43, -0.74, -0.18], [0.34, 1.06, 0.31], side * 0.04)
        volume(nil, [side * 0.47, -1.68, 0], [0.24, 0.35, 0.26])
        volume(nil, [side * 0.49, -2.63, 0], [0.2, 1.05, 0.21])
        volume(.calves, [side * 0.5, -2.45, -0.15], [0.25, 0.81, 0.25])
        volume(nil, [side * 0.5, -3.58, 0], [0.15, 0.32, 0.17])
        volume(nil, [side * 0.5, -3.83, 0.21], [0.2, 0.17, 0.47])
    }

    private func volume(
        _ group: MuscleGroup?,
        _ center: SIMD3<Float>,
        _ size: SIMD3<Float>,
        _ tilt: Float = 0
    ) {
        let geometry = group.map { muscleSurface(taper: $0.taper) } ?? SCNSphere(radius: 1)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor.systemGray
        material.lightingModel = .blinn
        material.specular.contents = UIColor.darkGray
        material.shininess = 0.35
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = group?.rawValue
        node.simdPosition = center
        node.simdScale = size
        node.eulerAngles.z = tilt
        root.addChildNode(node)
    }

    /// Revolve a tapered profile with a broad belly and narrower tendon ends.
    /// The profile derivative supplies smooth outward normals, including at the poles.
    private func muscleSurface(taper: Float) -> SCNGeometry {
        let segments = 32
        let bands = 20
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []
        for band in 0 ... bands {
            let angle = Float.pi * Float(band) / Float(bands)
            let height = cos(angle)
            let radius = sin(angle) * (1 + taper * height)
            let slope = height + taper * cos(2 * angle)
            let length = hypot(sin(angle), slope)
            for segment in 0 ..< segments {
                let longitude = 2 * Float.pi * Float(segment) / Float(segments)
                let radial = SCNVector3(cos(longitude), 0, sin(longitude))
                vertices.append(SCNVector3(radius * radial.x, height, radius * radial.z))
                let horizontal = sin(angle) / length
                normals.append(SCNVector3(horizontal * radial.x, slope / length, horizontal * radial.z))
                guard band < bands else { continue }
                let current = Int32(band * segments + segment)
                let next = Int32(band * segments + (segment + 1) % segments)
                let below = Int32(segments)
                if band > 0 {
                    indices += [current, next, current + below]
                }
                if band < bands - 1 {
                    indices += [next, next + below, current + below]
                }
            }
        }
        return SCNGeometry(
            sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
    }
}

private extension MuscleGroup {
    var taper: Float {
        switch self {
        case .forearms, .calves, .backLats: 0.48
        case .quads, .hamstrings, .sideDelts, .frontDelts, .rearDelts: 0.28
        case .chest, .abs, .glutes: -0.12
        case .biceps, .triceps, .upperBack: 0.16
        }
    }

    var anatomyTint: UIColor {
        switch self {
        case .chest, .quads, .upperBack, .forearms: .systemTeal
        case .backLats, .frontDelts, .hamstrings, .abs: .systemBlue
        case .rearDelts, .biceps, .glutes, .calves: .systemMint
        case .sideDelts, .triceps: .systemIndigo
        }
    }
}
