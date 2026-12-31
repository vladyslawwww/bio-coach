import SwiftUI

/// One thread: a hairline for its whole length, thick as far as it has come.
struct SpindleThreadShape: Shape {
    /// Position in the mark, or `nil` for a single level thread that fills the frame.
    var position: (index: Int, count: Int)?
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let line = line(in: rect)
        var path = Path()
        if progress < 1 {
            path.addPath(stroke(line, to: 1, width: max(1, line.thickness * 0.08)))
        }
        if progress > 0 {
            path.addPath(stroke(line, to: progress, width: line.thickness))
        }
        return path
    }

    private func line(in rect: CGRect) -> SpindleThreadLine {
        if let position {
            return SpindleGeometry(fitting: rect, count: position.count).line(position.index)
        }
        let radius = min(rect.height, rect.width) / 2
        return SpindleThreadLine(
            start: CGPoint(x: rect.minX + radius, y: rect.midY),
            end: CGPoint(x: rect.maxX - radius, y: rect.midY),
            thickness: radius * 2
        )
    }

    private func stroke(_ line: SpindleThreadLine, to progress: Double, width: Double) -> Path {
        var path = Path()
        path.move(to: line.start)
        path.addLine(to: line.point(at: progress))
        return path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// One thread as a view needs it. A `nil` progress means nothing is known, drawn as a faint hairline.
struct SpindleThread: Identifiable, Equatable {
    let id: Int
    let color: Color
    let progress: Double?
}

/// The mark as a picture. Never the only way a value is shown: put words beside it, then hide it from
/// VoiceOver.
struct SpindleMark: View {
    let threads: [SpindleThread]

    var body: some View {
        ZStack {
            ForEach(threads) { thread in
                SpindleThreadShape(position: (thread.id, threads.count), progress: thread.progress ?? 0)
                    .fill(thread.color)
                    .opacity(thread.progress == nil ? 0.45 : 1)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

extension SpindleMark {
    /// The logo: all five threads, complete.
    static var logo: Self {
        Self(progress: SpindleColor.dyes.map { _ in 1 })
    }

    /// Five pillars in their fixed order.
    init(progress: [Double?]) {
        self.init(
            threads: zip(SpindleColor.dyes, progress).enumerated().map {
                SpindleThread(id: $0.offset, color: $0.element.0, progress: $0.element.1)
            }
        )
    }

    /// One thread per step, such as the items of a list.
    init(steps: [Double], color: Color) {
        self.init(
            threads: steps.enumerated().map {
                SpindleThread(id: $0.offset, color: color, progress: $0.element)
            }
        )
    }
}
