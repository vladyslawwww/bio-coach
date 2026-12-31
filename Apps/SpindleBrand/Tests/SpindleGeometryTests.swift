import CoreGraphics
import Testing

// WHITEBOX: The apps and widget compile these shared sources directly, with no public library API.
@testable import SpindleBrand

struct SpindleGeometryTests {
    private let rect = CGRect(x: 10, y: 20, width: 300, height: 320)

    @Test(arguments: [1, 2, 3, 5, 8, 12], [0.0, 0.05, 0.4, 1.0])
    func everyThreadStaysInsideItsFrame(count: Int, progress: Double) {
        for index in 0 ..< count {
            let shape = SpindleThreadShape(position: (index, count), progress: progress)
            #expect(rect.contains(shape.path(in: rect).boundingRect))
        }
    }

    @Test func theMiddleThreadIsLongestAndTheMarkIsBalanced() {
        let geometry = SpindleGeometry(fitting: rect)
        let lengths = (0 ..< 5).map { index in
            let line = geometry.line(index)
            return line.end.x - line.start.x
        }
        #expect(lengths[2] == lengths.max())
        #expect(abs(lengths[0] - lengths[4]) < 0.001)
        #expect(abs(lengths[1] - lengths[3]) < 0.001)
        #expect(lengths[1] > lengths[0])
    }

    @Test func neighbouringThreadsDoNotTouch() {
        for count in [2, 5, 9] {
            let geometry = SpindleGeometry(fitting: rect, count: count)
            let lines = (0 ..< count).map(geometry.line)
            for (upper, lower) in zip(lines, lines.dropFirst()) {
                let gap = (lower.start.y + lower.end.y) / 2 - (upper.start.y + upper.end.y) / 2
                let tilt = SpindleGeometry.tiltDegrees * .pi / 180
                #expect(gap * cos(tilt) > upper.thickness)
            }
        }
    }

    @Test func progressFillsFromTheStart() {
        let line = SpindleGeometry(fitting: rect).line(2)
        #expect(line.point(at: 0) == line.start)
        #expect(line.point(at: 1) == line.end)
        #expect(line.point(at: 2) == line.end)
        #expect(abs(line.point(at: 0.5).x - rect.midX) < 0.001)
    }

    @Test func aLevelThreadFillsItsFrame() {
        let frame = CGRect(x: 0, y: 0, width: 200, height: 10)
        let bounds = SpindleThreadShape(progress: 1).path(in: frame).boundingRect
        #expect(abs(bounds.width - 200) < 0.5)
        #expect(abs(bounds.height - 10) < 0.5)
    }
}
