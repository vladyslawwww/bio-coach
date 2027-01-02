public import CoreGraphics

/// Text read from a photo, in reading order.
public struct LabelScan: Equatable, Sendable {
    /// One printed line, joined from the pieces the recogniser found side by side.
    public struct Row: Equatable, Sendable {
        public let text: String
        /// Lowest confidence of its pieces, from 0 to 1.
        public let confidence: Double
        /// Text height in pixels. Product names are usually the tallest text.
        public let height: Double

        /// Horizontal span after straightening the photo. Text-only input has no geometry.
        let span: ClosedRange<Double>?

        public init(text: String, confidence: Double = 1, height: Double = 1) {
            self.init(text: text, confidence: confidence, height: height, span: nil)
        }

        fileprivate init(text: String, confidence: Double, height: Double, span: ClosedRange<Double>?) {
            self.span = span
            self.text = text
            self.confidence = confidence
            self.height = height
        }
    }

    public let rows: [Row]

    public init(rows: [Row]) {
        self.rows = rows
    }

    /// Joins recognised pieces into printed lines. Each piece's own slope is followed to its neighbour,
    /// because text
    /// on a tub or bottle curves and no single rotation straightens it.
    public init(pieces: [RecognizedPiece]) {
        let ordered = pieces.filter { $0.width > 0 && $0.height > 0 }
        let tilt = Self.median(ordered.map(\.angle))
        let placed = ordered.map { Placed(piece: $0, tilt: tilt) }.sorted { $0.start.x < $1.start.x }
        var lines: [[Placed]] = []
        for piece in placed {
            let level = lines.indices.filter { lines[$0].last?.verticalGap(to: piece) != nil }
            // A piece belongs to its neighbour, not to text further left that the neighbour hides.
            let neighbours = level.filter { one in
                !level.contains { Self.start(of: lines[$0]) >= Self.end(of: lines[one]) }
            }
            let best = neighbours.min {
                (lines[$0].last?.verticalGap(to: piece) ?? .infinity)
                    < (lines[$1].last?.verticalGap(to: piece) ?? .infinity)
            }
            if let best, lines[best].last?.startsAnotherPanel(piece) == false {
                lines[best].append(piece)
            } else {
                lines.append([piece])
            }
        }
        rows = lines.sorted { Self.top(of: $0) < Self.top(of: $1) }.map { line in
            let edges = line.flatMap { [Double($0.start.x), Double($0.end.x)] }
            return Row(
                text: line.map(\.piece.text).joined(separator: " "),
                confidence: line.map(\.piece.confidence).min() ?? 0,
                height: line.map(\.piece.height).max() ?? 0,
                span: (edges.min() ?? 0) ... (edges.max() ?? 0)
            )
        }
    }

    /// Where the last piece of a line starts and ends.
    private static func start(of line: [Placed]) -> Double {
        line.last.map { Double($0.start.x) } ?? -.infinity
    }

    private static func end(of line: [Placed]) -> Double {
        line.last.map { Double($0.end.x) } ?? -.infinity
    }

    private static func top(of line: [Placed]) -> Double {
        median(line.map { Double($0.start.y + $0.end.y) / 2 })
    }

    private static func median(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.sorted()[values.count / 2]
    }
}

/// A run of text the recogniser found, with the ends of its middle line in pixels from the top left.
public struct RecognizedPiece: Equatable, Sendable {
    public let text: String
    public let confidence: Double
    public let start: CGPoint
    public let end: CGPoint
    public let height: Double

    public init(text: String, confidence: Double, start: CGPoint, end: CGPoint, height: Double) {
        self.text = text
        self.confidence = confidence
        self.start = start
        self.end = end
        self.height = height
    }

    /// From the top and bottom corners of its left and right edge.
    public init(
        text: String,
        confidence: Double,
        left: (top: CGPoint, bottom: CGPoint),
        right: (top: CGPoint, bottom: CGPoint)
    ) {
        self.init(
            text: text,
            confidence: confidence,
            start: CGPoint(x: (left.top.x + left.bottom.x) / 2, y: (left.top.y + left.bottom.y) / 2),
            end: CGPoint(x: (right.top.x + right.bottom.x) / 2, y: (right.top.y + right.bottom.y) / 2),
            height: hypot(left.top.x - left.bottom.x, left.top.y - left.bottom.y)
        )
    }

    var width: Double {
        hypot(end.x - start.x, end.y - start.y)
    }

    var angle: Double {
        atan2(end.y - start.y, end.x - start.x)
    }
}

/// A piece after the photo's overall tilt is removed.
private struct Placed {
    let piece: RecognizedPiece
    let start: CGPoint
    let end: CGPoint

    init(piece: RecognizedPiece, tilt: Double) {
        self.piece = piece
        start = Self.rotate(piece.start, by: -tilt)
        end = Self.rotate(piece.end, by: -tilt)
    }

    private var slope: Double {
        end.x == start.x ? 0 : (end.y - start.y) / (end.x - start.x)
    }

    /// How far apart two lines are where they would meet, or nil when they are not on one printed line.
    func verticalGap(to next: Self) -> Double? {
        let smaller = min(piece.height, next.piece.height)
        // Overlapping pieces are stacked lines, not neighbours.
        guard next.start.x > end.x - smaller else { return nil }
        let middle = (end.x + next.start.x) / 2
        let mine = end.y + slope * (middle - end.x)
        let other = next.start.y + next.slope * (middle - next.start.x)
        let gap = abs(mine - other)
        return gap < smaller * 0.5 ? gap : nil
    }

    /// A title beside small print, or words far to the right. A table's value column has the size of its
    /// names
    /// and starts with a number.
    func startsAnotherPanel(_ next: Self) -> Bool {
        let (small, large) = (min(piece.height, next.piece.height), max(piece.height, next.piece.height))
        let gap = next.start.x - end.x
        return large > small * 1.8
            || gap > large * 20
            || (gap > large * 6 && next.piece.text.first?.isLetter == true)
    }

    private static func rotate(_ point: CGPoint, by angle: Double) -> CGPoint {
        CGPoint(
            x: point.x * cos(angle) - point.y * sin(angle),
            y: point.x * sin(angle) + point.y * cos(angle)
        )
    }
}
