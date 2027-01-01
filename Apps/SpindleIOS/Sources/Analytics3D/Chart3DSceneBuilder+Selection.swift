import SceneKit
import SpindleAnalytics
import SwiftUI

extension Chart3DSceneBuilder {
    static func updateSelection(
        in scene: SCNScene,
        previousID: String?,
        selectedID: String?,
        barLookup: [String: SurfaceBarPoint],
        scatterLookup: [String: ScatterPoint3D]
    ) {
        let affected = Set([previousID, selectedID].compactMap(\.self))
        for id in affected {
            guard let node = scene.rootNode.childNode(withName: id, recursively: false) else { continue }
            let isSelected = id == selectedID
            if let bar = barLookup[id] {
                applyBarSelection(node: node, bar: bar, isSelected: isSelected)
            } else if let pt = scatterLookup[id] {
                applyScatterSelection(node: node, point: pt, isSelected: isSelected)
            }
        }
    }

    private static func applyBarSelection(
        node: SCNNode,
        bar: SurfaceBarPoint,
        isSelected: Bool
    ) {
        let baseColor = UIColor(color(for: bar.pillarTag))
        node.geometry?.materials = [
            makePBRMaterial(color: baseColor, intensity: bar.intensity, selected: isSelected),
        ]
    }

    private static func applyScatterSelection(
        node: SCNNode,
        point: ScatterPoint3D,
        isSelected: Bool
    ) {
        let baseColor = UIColor(color(for: point.pillarTag))
        if let sphere = node.geometry as? SCNSphere {
            sphere.radius = isSelected ? 0.20 : 0.14
        }
        node.geometry?.materials = [
            makePBRMaterial(color: baseColor, intensity: 0.85, selected: isSelected),
        ]
    }
}
