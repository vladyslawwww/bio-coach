import SceneKit
import SpindleAnalytics
import SwiftUI

enum Chart3DVisualMode: String, CaseIterable, Identifiable {
    case terrain = "3D Terrain"
    case cloud = "3D Cloud"
    case chart2D = "2D Chart"

    var id: String {
        rawValue
    }
}

struct Chart3DInspectedPoint: Equatable {
    let id: String
    let headline: String
    let detail: String
    let pillarTag: String
}

/// Builds a studio-lit, PBR SceneKit 3D visualization from deterministic analytics data.
enum Chart3DSceneBuilder {
    static let defaultCameraPosition = SCNVector3(5.6, 5.4, 6.8)
    static let defaultLookTarget = SCNVector3(0, 0.9, 0)

    static func makeScene(
        report: HistoricalAnalyticsLensReport,
        mode: Chart3DVisualMode,
        selection: (row: Int?, id: String?),
        isDark: Bool,
        reduceMotion: Bool
    ) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(SpindlePalette.surfaceSunken)
        addStudioLights(to: scene, isDark: isDark)
        addCamera(to: scene)
        addBasePlatform(to: scene, isDark: isDark)

        if mode == .cloud, !report.scatterPoints.isEmpty {
            addScatterCloud(
                points: report.scatterPoints,
                selectedID: selection.id,
                to: scene,
                reduceMotion: reduceMotion
            )
        } else {
            addTerrainBars(
                report: report,
                isolatedRow: selection.row,
                selectedID: selection.id,
                to: scene,
                reduceMotion: reduceMotion
            )
        }
        return scene
    }

    static func color(for pillarTag: String) -> Color {
        switch pillarTag {
        case "strength": SpindlePalette.strength
        case "longevity": SpindlePalette.longevity
        case "physique": SpindlePalette.physique
        case "consistency": SpindlePalette.consistency
        case "readiness": SpindlePalette.readiness
        default: SpindlePalette.strength
        }
    }

    static func addStudioLights(to scene: SCNScene, isDark: Bool) {
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.intensity = isDark ? 1250 : 1050
        keyLight.castsShadow = true
        keyLight.shadowRadius = 4
        keyLight.shadowColor = UIColor.black.withAlphaComponent(isDark ? 0.45 : 0.18)
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.position = SCNVector3(6, 10, 8)
        keyNode.look(at: defaultLookTarget)
        scene.rootNode.addChildNode(keyNode)

        let rimLight = SCNLight()
        rimLight.type = .omni
        rimLight.intensity = isDark ? 280 : 180
        rimLight.color = UIColor.lightGray
        let rimNode = SCNNode()
        rimNode.light = rimLight
        rimNode.position = SCNVector3(-6, 5, -6)
        scene.rootNode.addChildNode(rimNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = isDark ? 360 : 520
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }

    private static func addCamera(to scene: SCNScene) {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.1
        camera.zFar = 100
        let cameraNode = SCNNode()
        cameraNode.name = "mainCamera"
        cameraNode.camera = camera
        cameraNode.position = defaultCameraPosition
        cameraNode.look(at: defaultLookTarget)
        scene.rootNode.addChildNode(cameraNode)
    }

    private static func addBasePlatform(to scene: SCNScene, isDark: Bool) {
        let platform = SCNBox(width: 6.4, height: 0.12, length: 5.2, chamferRadius: 0.04)
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = UIColor(SpindlePalette.surfaceCard)
        mat.roughness.contents = isDark ? 0.55 : 0.72
        mat.metalness.contents = isDark ? 0.15 : 0.04
        platform.materials = [mat]

        let node = SCNNode(geometry: platform)
        node.position = SCNVector3(0, -0.06, 0)
        scene.rootNode.addChildNode(node)
        addGridLines(to: scene)
    }

    private static func addGridLines(to scene: SCNScene) {
        let lineMaterial = SCNMaterial()
        lineMaterial.diffuse.contents = UIColor(SpindlePalette.strokeSubtle)
        for idx in -3 ... 3 {
            let xLine = SCNBox(width: 0.015, height: 0.005, length: 4.8, chamferRadius: 0)
            xLine.materials = [lineMaterial]
            let xNode = SCNNode(geometry: xLine)
            xNode.position = SCNVector3(Float(idx) * 0.85, 0.004, 0)
            scene.rootNode.addChildNode(xNode)
        }
        for idx in -2 ... 2 {
            let zLine = SCNBox(width: 5.8, height: 0.005, length: 0.015, chamferRadius: 0)
            zLine.materials = [lineMaterial]
            let zNode = SCNNode(geometry: zLine)
            zNode.position = SCNVector3(0, 0.004, Float(idx) * 0.9)
            scene.rootNode.addChildNode(zNode)
        }
    }
}
