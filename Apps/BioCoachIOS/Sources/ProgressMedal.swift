import BioCoachAnalytics
import SceneKit
import SwiftUI

extension ProgressMilestones.Track {
    var rankTitle: String {
        switch earned.last {
        case 1: "First Light"
        case 5: "Momentum"
        case 10: "Steady Hand"
        case 25: "Pathfinder"
        case 50: "Vanguard"
        case 100: "Centurion"
        case 250: "Titan"
        case 500: "Legend"
        case 1000: "Constellation"
        default: "First Light · Locked"
        }
    }

    var emblem: (symbol: String, tint: Color) {
        switch id {
        case "training": ("dumbbell.fill", .orange)
        case "hydration": ("drop.fill", .cyan)
        case "supplements": ("pills.fill", .purple)
        case "health": ("heart.fill", .pink)
        case "nutrition": ("leaf.fill", .mint)
        default: ("figure.stand", .indigo)
        }
    }
}

struct ProgressMedal: UIViewRepresentable {
    let track: ProgressMilestones.Track
    let reduceMotion: Bool
    let tilt: CGFloat

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let signature = "\(track.id)-\(track.earned.count)-\(reduceMotion)"
        if view.scene?.rootNode.name == signature {
            view.scene?.rootNode.childNode(withName: "pivot", recursively: false)?.eulerAngles
                .y = Float(tilt) * .pi / 180
            return
        }
        let scene = SCNScene()
        scene.rootNode.name = signature
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.23
        camera.position.z = 6
        scene.rootNode.addChildNode(camera)
        let medal = SCNNode()
        let pivot = SCNNode()
        pivot.name = "pivot"
        scene.rootNode.addChildNode(pivot)
        pivot.addChildNode(medal)
        assemble(medal)
        for x: Float in [-4, 4] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = .omni
            light.light?.intensity = x < 0 ? 1050 : 550
            light.position = SCNVector3(x, -x, 5)
            scene.rootNode.addChildNode(light)
        }
        view.scene = scene
        view.pointOfView = camera
        if !reduceMotion {
            medal.eulerAngles.y = -1.25
            let reveal = SCNAction.rotateBy(x: 0, y: 1.25, z: 0, duration: 0.65)
            reveal.timingMode = .easeOut
            medal.runAction(reveal)
        }
    }

    private func assemble(_ medal: SCNNode) {
        let rank = track.earned.count
        let accent = rank == 0 ? UIColor.systemGray : UIColor(track.emblem.tint)
        let trim: UIColor = rank >= 4 ? .systemYellow : .lightGray
        let core = SCNCylinder(radius: 1, height: 0.24)
        core.radialSegmentCount = 12
        let base = piece(core, color: .darkGray, parent: medal)
        base.eulerAngles.x = .pi / 2
        for radius: CGFloat in [0.76, 0.96] {
            let ring = SCNTorus(ringRadius: radius, pipeRadius: 0.025)
            ring.ringSegmentCount = 12
            let bezel = piece(ring, color: radius > 0.9 ? trim : accent, parent: medal)
            bezel.eulerAngles.x = .pi / 2
            bezel.position.z = 0.13
        }
        for index in 0 ..< 36 {
            let angle = Float(index) * .pi / 18
            let lit = index < rank * 4
            let mark = piece(
                SCNBox(width: 0.045, height: 0.1, length: 0.05, chamferRadius: 0.012),
                color: lit ? accent : .systemGray,
                parent: medal
            )
            mark.position = SCNVector3(-sin(angle) * 0.85, cos(angle) * 0.85, 0.135)
            mark.eulerAngles.z = angle
            if lit {
                mark.geometry?.firstMaterial?.emission.contents = accent.withAlphaComponent(0.35)
            }
        }
        addEmblem(medal, accent: accent)
    }

    private func addEmblem(_ medal: SCNNode, accent: UIColor) {
        let icon = SCNPlane(width: 1, height: 1)
        let config = UIImage.SymbolConfiguration(pointSize: 180, weight: .bold)
        let image = UIImage(systemName: track.emblem.symbol, withConfiguration: config)
        icon.height = (image?.size.height ?? 1) / max(1, image?.size.width ?? 1)
        if icon.height > 1 {
            icon.width = 1 / icon.height
            icon.height = 1
        }
        let face = piece(icon, color: accent, parent: medal)
        face.position.z = 0.16
        if let image {
            let texture = UIGraphicsImageRenderer(size: image.size).image { _ in
                image.withTintColor(.white, renderingMode: .alwaysOriginal).draw(at: .zero)
            }
            icon.firstMaterial?.diffuse.contents = texture
        }
        icon.firstMaterial?.lightingModel = .constant
    }

    private func piece(_ geometry: SCNGeometry, color: UIColor, parent: SCNNode) -> SCNNode {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = color
        material.specular.contents = UIColor.white
        material.shininess = 0.55
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        parent.addChildNode(node)
        return node
    }
}
