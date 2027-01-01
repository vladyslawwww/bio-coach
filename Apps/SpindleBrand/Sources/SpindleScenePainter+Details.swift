import SwiftUI

/// What belongs to one scene only: steam, a falling drop, the moon on the water.
extension SpindleScenePainter {
    func drawDetails(in context: GraphicsContext) {
        var steam = context
        steam.opacity = weight(of: .eat)
        var ripples = context
        ripples.opacity = weight(of: .drink)
        var reflection = context
        reflection.opacity = weight(of: .windDown)
        if steam.opacity > 0 {
            drawSteam(in: steam)
        }
        if ripples.opacity > 0 {
            drawRipples(in: ripples)
        }
        if reflection.opacity > 0 {
            drawReflection(in: reflection)
        }
    }

    private func drawSteam(in context: GraphicsContext) {
        for index in 0 ..< 3 {
            let number = Double(index)
            let start = stage.midX + (number - 1) * stage.height * 0.16
            var wisp = Path()
            wisp.addLines((0 ... 20).map { step in
                let along = Double(step) / 20
                return CGPoint(
                    x: start + sin(along * 5 - time * 1.1 + number) * 5 * along,
                    y: stage.minY + stage.height * (0.22 - along * 0.3)
                )
            })
            var layer = context
            layer.opacity *= 0.35 + 0.2 * sin(time * 0.8 + number * 2)
            layer.stroke(wisp, with: .color(glow.color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    /// A drop falls, then two rings run out from it.
    private func drawRipples(in context: GraphicsContext) {
        let phase = time.truncatingRemainder(dividingBy: 5) / 5
        let water = CGPoint(x: stage.minX + stage.width * 0.3, y: stage.minY + stage.height * 0.4)
        let color = GraphicsContext.Shading.color(sky.dye(0).color)
        if phase < 0.25 {
            let height = stage.height * 0.45 * (1 - pow(phase / 0.25, 2))
            context.fill(Path.circle(CGPoint(x: water.x, y: water.y - height), 3.5), with: color)
            return
        }
        for index in 0 ..< 2 {
            let spread = (phase - 0.25) * 1.3 - Double(index) * 0.14
            guard spread > 0 else { continue }
            let half = CGSize(width: spread * stage.width * 0.22, height: spread * stage.height * 0.07)
            var ring = context
            ring.opacity *= max(0, 1 - spread) * 0.8
            ring.stroke(
                Path(ellipseIn: CGRect(
                    x: water.x - half.width,
                    y: water.y + 4 - half.height,
                    width: half.width * 2,
                    height: half.height * 2
                )),
                with: color,
                lineWidth: 1.8
            )
        }
    }

    private func drawReflection(in context: GraphicsContext) {
        for index in 0 ..< 5 {
            let number = Double(index)
            let half = (16 - number * 2.4) * (1 + 0.2 * sin(time * 0.6 + number))
            let level = stage.minY + stage.height * (0.66 + number * 0.075)
            var line = Path()
            line.move(to: CGPoint(x: stage.minX + stage.width * 0.72 - half, y: level))
            line.addLine(to: CGPoint(x: stage.minX + stage.width * 0.72 + half, y: level))
            var layer = context
            layer.opacity *= 0.5 - 0.08 * number
            layer.stroke(line, with: .color(glow.color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}

extension Path {
    static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
    }
}
