import Foundation

/// Where one thread of the mark starts and ends, and how thick it is.
struct SpindleThreadLine: Equatable {
    let start: CGPoint
    let end: CGPoint
    let thickness: Double

    /// The end of the filled part. Even a little progress shows as a dot of thread.
    func point(at progress: Double) -> CGPoint {
        let share = min(1, max(0, progress))
        return CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share)
    }
}

/// Lays out the mark: straight threads, wound at an angle, longest in the middle.
struct SpindleGeometry: Equatable {
    static let tiltDegrees = 20.0
    /// The mark was drawn on a square of this size, centred on zero.
    private static let side = 232.0
    private static let halfHeight = 100.0
    private static let longest = 226.0
    /// How long the outermost threads are next to the longest one.
    private static let endShare = 0.36
    private static let maxThickness = 34.0

    let rect: CGRect
    let count: Int

    /// The largest mark that stays inside the rectangle.
    init(fitting rect: CGRect, count: Int = 5) {
        self.rect = rect
        self.count = max(1, count)
    }

    func line(_ index: Int) -> SpindleThreadLine {
        let pitch = 2 * Self.halfHeight / Double(count)
        let thickness = min(pitch * 0.8, Self.maxThickness)
        let height = pitch * (Double(index) + 0.5) - Self.halfHeight
        let distance = min(1, abs(height) / (Self.halfHeight * 0.8))
        let share = Self.endShare + (1 - Self.endShare) * (1 - distance * distance).squareRoot()
        let half = max(6, Self.longest * share - thickness) / 2
        let angle = Self.tiltDegrees * .pi / 180
        let across = half * cos(angle)
        let rise = half * sin(angle)
        let scale = min(rect.width, rect.height) / Self.side
        func placed(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.midX + x * scale, y: rect.midY + y * scale)
        }
        return SpindleThreadLine(
            start: placed(-across, height + rise),
            end: placed(across, height - rise),
            thickness: thickness * scale
        )
    }
}
