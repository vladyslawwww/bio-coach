import SceneKit
import SpindleAnalytics
import SwiftUI

extension Chart3DSceneBuilder {
    static func addTerrainBars(
        report: HistoricalAnalyticsLensReport,
        isolatedRow: Int?,
        selectedID: String?,
        to scene: SCNScene,
        reduceMotion: Bool
    ) {
        let colCount = max(1, report.columnLabels.count)
        let rows = Set(report.bars.map(\.rowIndex)).sorted()
        let rowCount = isolatedRow == nil ? max(1, rows.count) : 1
        let spacingX: Float = min(0.76, 5.2 / Float(colCount))
        let spacingZ: Float = min(0.84, 4.1 / Float(rowCount))
        let barWidth = CGFloat(spacingX * 0.64)
        let barDepth = CGFloat(spacingZ * 0.62)

        for bar in report.bars where isolatedRow == nil || bar.rowIndex == isolatedRow {
            let row = isolatedRow == nil ? rows.firstIndex(of: bar.rowIndex) ?? 0 : 0
            // Keep zero values inspectable as flat markers without inflating small observations.
            let height = CGFloat(max(0.012, bar.normalizedHeight * 3.15))
            let box = SCNBox(
                width: barWidth,
                height: height,
                length: barDepth,
                chamferRadius: min(0.055, height / 3, barWidth / 3, barDepth / 3)
            )
            let baseColor = UIColor(color(for: bar.pillarTag))
            box.materials = [makePBRMaterial(
                color: baseColor,
                intensity: bar.intensity,
                selected: selectedID == bar.id
            )]

            let xPos = (Float(bar.columnIndex) - Float(colCount - 1) / 2.0) * spacingX
            let zPos = (Float(row) - Float(rowCount - 1) / 2.0) * spacingZ
            let node = SCNNode(geometry: box)
            node.name = bar.id
            node.position = SCNVector3(xPos, Float(height) / 2.0, zPos)

            if !reduceMotion {
                node.scale = SCNVector3(1, 0.05, 1)
                let destination = node.position
                node.position.y *= 0.05
                let rise = SCNAction.group([
                    .scale(to: 1, duration: 0.38),
                    .move(to: destination, duration: 0.38),
                ])
                rise.timingMode = .easeOut
                let delay = Double(bar.columnIndex) * 0.025 + Double(bar.rowIndex) * 0.02
                node.runAction(.sequence([.wait(duration: min(delay, 0.35)), rise]))
            }
            scene.rootNode.addChildNode(node)
        }
    }

    static func addScatterCloud(
        points: [ScatterPoint3D],
        selectedID: String?,
        to scene: SCNScene,
        reduceMotion: Bool
    ) {
        for (idx, pt) in points.enumerated() {
            let isSelected = selectedID == pt.id
            let sphere = SCNSphere(radius: isSelected ? 0.20 : 0.14)
            sphere.segmentCount = 24
            let baseColor = UIColor(color(for: pt.pillarTag))
            sphere.materials = [makePBRMaterial(color: baseColor, intensity: 0.85, selected: isSelected)]

            let xPos = Float(pt.axisX - 0.5) * 4.8
            let yPos = Float(0.35 + pt.axisY * 2.8)
            let zPos = Float(pt.axisZ - 0.5) * 3.8

            let orb = SCNNode(geometry: sphere)
            orb.name = pt.id
            orb.position = SCNVector3(xPos, yPos, zPos)

            let stem = SCNCylinder(radius: 0.016, height: CGFloat(yPos))
            let stemMat = SCNMaterial()
            stemMat.diffuse.contents = baseColor.withAlphaComponent(0.35)
            stem.materials = [stemMat]
            let stemNode = SCNNode(geometry: stem)
            stemNode.position = SCNVector3(xPos, yPos / 2.0, zPos)
            scene.rootNode.addChildNode(stemNode)

            if !reduceMotion {
                orb.scale = SCNVector3(0.05, 0.05, 0.05)
                let pop = SCNAction.scale(to: 1.0, duration: 0.34)
                pop.timingMode = .easeOut
                orb.runAction(.sequence([.wait(duration: min(Double(idx) * 0.015, 0.35)), pop]))
            }
            scene.rootNode.addChildNode(orb)
        }
    }

    static func makePBRMaterial(
        color: UIColor,
        intensity: Double,
        selected: Bool
    ) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = color
        mat.roughness.contents = selected ? 0.16 : 0.30
        mat.metalness.contents = selected ? 0.25 : 0.12
        let glowAlpha: CGFloat = selected ? 0.22 : CGFloat(max(0.01, intensity * 0.05))
        mat.emission.contents = color.withAlphaComponent(glowAlpha)
        return mat
    }
}
