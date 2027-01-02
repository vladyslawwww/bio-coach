import SwiftUI

/// Draws one moment of a scene, or of the change from one scene to the next.
struct SpindleScenePainter {
    let sky: SpindleSky
    let from: SpindleScene
    let to: SpindleScene
    /// How far the change has come, eased, from 0 to 1.
    let share: Double
    let time: Double
    /// Where the threads are. The sky fills everything above.
    let stage: CGRect

    private static let points = 56

    private func blend(_ first: Double, _ second: Double) -> Double {
        first + (second - first) * share
    }

    func weight(of scene: SpindleScene) -> Double {
        to == scene ? (from == scene ? 1 : share) : (from == scene ? 1 - share : 0)
    }

    private var tint: SpindleRGB {
        sky.dye(from.dye).mixed(with: sky.dye(to.dye), by: share)
    }

    var glow: SpindleRGB {
        sky.isDark ? tint.mixed(with: SpindleRGB(0xFFF3DC), by: 0.72) : tint.mixed(with: .white, by: 0.35)
    }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let everything = CGRect(origin: .zero, size: size)
        context.fill(Path(everything), with: .linearGradient(
            Gradient(colors: [sky.top.color, sky.base.color]),
            startPoint: .zero,
            endPoint: CGPoint(x: 0, y: stage.maxY)
        ))
        drawStars(in: context, size: size)
        drawHalo(in: context, size: size)
        let threadsBefore = to.threadsBeforeLight
        for index in 0 ..< 5 {
            if index == threadsBefore {
                drawLight(in: context)
            }
            drawThread(index, in: context)
        }
        if threadsBefore >= 5 {
            drawLight(in: context)
        }
        drawDetails(in: context)
        drawGround(in: context, size: size)
    }

    // MARK: - Sky

    private func drawStars(in context: GraphicsContext, size: CGSize) {
        guard sky.hasStars else { return }
        for index in 0 ..< 40 {
            let number = Double(index)
            var star = context
            star.opacity = (0.25 + Double(index % 5) * 0.1) * (0.75 + 0.25 * sin(time * 0.7 + number))
            let center = CGPoint(
                x: (number * 73.7).truncatingRemainder(dividingBy: 100) / 100 * size.width,
                y: (number * number * 17.3)
                    .truncatingRemainder(dividingBy: max(1, stage.minY + stage.height * 0.55))
            )
            star.fill(
                Path.circle(center, index % 7 == 0 ? 1.2 : 0.7),
                with: .color(SpindleRGB(0xDFE5FF).color)
            )
        }
    }

    private var light: SpindleScene.Light {
        let first = from.light(time: time, in: stage.size)
        let second = to.light(time: time, in: stage.size)
        return SpindleScene.Light(
            center: placed(first.center, second.center),
            radius: blend(first.radius, second.radius),
            opacity: blend(first.opacity, second.opacity)
        )
    }

    private func drawHalo(in context: GraphicsContext, size: CGSize) {
        let light = light
        guard light.opacity > 0 else { return }
        var halo = context
        halo.opacity = light.opacity * (sky.isDark ? 0.53 : 0.47)
        let color = glow.mixed(with: tint, by: 0.35).color
        // Words stand above the stage, so the glow is gone before it reaches them.
        halo.clipToLayer { mask in
            mask.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [.clear, .black]),
                startPoint: CGPoint(x: 0, y: stage.minY),
                endPoint: CGPoint(x: 0, y: stage.minY + stage.height * 0.35)
            ))
        }
        // Falls off like a real glow and leaves no visible edge.
        halo.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [1, 0.72, 0.4, 0.17, 0.04, 0].map { color.opacity($0) }),
            center: light.center,
            startRadius: 0,
            endRadius: max(60, stage.height * 0.72)
        ))
    }

    private func drawLight(in context: GraphicsContext) {
        let light = light
        guard light.opacity > 0, light.radius >= 1 else { return }
        var disc = context
        disc.opacity = light.opacity
        let color = sky.isDark ? glow.mixed(with: .white, by: 0.4) : tint.mixed(with: .white, by: 0.08)
        disc.fill(Path.circle(light.center, light.radius), with: .color(color.color))
    }

    // MARK: - Threads

    private func placed(_ first: CGPoint, _ second: CGPoint) -> CGPoint {
        CGPoint(x: blend(first.x, second.x), y: stage.minY + blend(first.y, second.y))
    }

    private func drawThread(_ index: Int, in context: GraphicsContext) {
        let line = (0 ... Self.points).map { step in
            let along = Double(step) / Double(Self.points)
            return placed(
                from.point(thread: index, along: along, time: time, in: stage.size),
                to.point(thread: index, along: along, time: time, in: stage.size)
            )
        }
        var path = Path()
        path.addLines(line)
        drawLand(under: path, line: line, index: index, in: context)
        context.stroke(path, with: .color(sky.dye(index).color), style: StrokeStyle(
            lineWidth: blend(from.thickness(in: stage.size), to.thickness(in: stage.size)),
            lineCap: .round,
            lineJoin: .round
        ))
    }

    /// Gone before the threads close into rings, which have no land under them.
    private var landShare: Double {
        let share = blend(from.hasLand ? 1 : 0, to.hasLand ? 1 : 0)
        return max(0, 2 * share - 1)
    }

    private func drawLand(under path: Path, line: [CGPoint], index: Int, in context: GraphicsContext) {
        let amount = landShare
        guard amount > 0, let first = line.first, let last = line.last else { return }
        // The land always reaches the edges. Threads that pull in would leave it ending in a hard line.
        let left = min(stage.minX, first.x)
        let right = max(stage.maxX, last.x)
        var land = path
        land.addLine(to: CGPoint(x: right, y: last.y))
        land.addLine(to: CGPoint(x: right, y: stage.maxY))
        land.addLine(to: CGPoint(x: left, y: stage.maxY))
        land.addLine(to: CGPoint(x: left, y: first.y))
        land.closeSubpath()
        var layer = context
        layer.opacity = amount
        let depth = (sky.isDark ? 0.1 : 0.07) + Double(index) * (sky.isDark ? 0.055 : 0.05)
        layer.fill(
            land,
            with: .color(sky.top.mixed(with: sky.base, by: 0.6).mixed(with: tint, by: depth).color)
        )
    }

    /// The land fades into the ground, so what stands below it has a plain background.
    private func drawGround(in context: GraphicsContext, size: CGSize) {
        let fade = stage.height * 0.22
        let base = sky.base.color
        var land = context
        land.opacity = landShare
        land.fill(
            Path(CGRect(x: 0, y: stage.maxY - fade, width: size.width, height: fade)),
            with: .linearGradient(
                Gradient(colors: [base.opacity(0), base]),
                startPoint: CGPoint(x: 0, y: stage.maxY - fade),
                endPoint: CGPoint(x: 0, y: stage.maxY)
            )
        )
    }
}
