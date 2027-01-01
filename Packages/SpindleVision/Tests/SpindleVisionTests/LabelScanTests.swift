import CoreGraphics
import Foundation
import SpindleVision
import Testing

@Suite("Label rows")
struct LabelScanTests {
    private func piece(
        _ text: String,
        x: Double,
        y: Double,
        width: Double = 100,
        rise: Double = 0,
        height: Double = 20
    ) -> RecognizedPiece {
        RecognizedPiece(
            text: text,
            confidence: 1,
            start: CGPoint(x: x, y: y),
            end: CGPoint(x: x + width, y: y + rise),
            height: height
        )
    }

    @Test("Joins pieces on one line and keeps lines apart") func joinsPiecesOnOneLineAndKeepsLinesApart() {
        let scan = LabelScan(pieces: [
            piece("Salt", x: 0, y: 130), piece("12 g", x: 300, y: 102),
            piece("Protein", x: 0, y: 100), piece("1 g", x: 300, y: 131),
        ])
        #expect(scan.rows.map(\.text) == ["Protein 12 g", "Salt 1 g"])
    }

    @Test("A tilted photo reads the same", arguments: [-0.35, -0.1, 0.1, 0.35])
    func aTiltedPhotoReadsTheSame(angle: Double) {
        func turned(_ text: String, _ x: Double, _ y: Double) -> RecognizedPiece {
            func turn(_ x: Double) -> CGPoint {
                CGPoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle))
            }
            return RecognizedPiece(text: text, confidence: 1, start: turn(x), end: turn(x + 100), height: 20)
        }
        let scan = LabelScan(pieces: [
            turned("Protein", 0, 100), turned("12 g", 400, 100), turned("Salt", 0, 130), turned(
                "1 g",
                400,
                130
            ),
        ])
        #expect(scan.rows.map(\.text) == ["Protein 12 g", "Salt 1 g"])
    }

    @Test("Follows text that curves around a tub") func followsTextThatCurvesAroundATub() {
        /// Both lines drop toward the edges by more than the distance between them.
        func curved(_ text: String, _ x: Double, _ y: Double) -> RecognizedPiece {
            func drop(_ x: Double) -> Double {
                (x - 300) * (x - 300) / 2500
            }
            return piece(text, x: x, y: y + drop(x), rise: drop(x + 100) - drop(x))
        }
        let scan = LabelScan(pieces: [
            curved("Energy", 0, 100), curved("per", 130, 100), curved("serving", 260, 100), curved(
                "90 kcal",
                390,
                100
            ),
            curved("Fat", 0, 130), curved("per", 130, 130), curved("serving", 260, 130), curved(
                "2 g",
                390,
                130
            ),
        ])
        #expect(scan.rows.map(\.text) == ["Energy per serving 90 kcal", "Fat per serving 2 g"])
    }

    @Test("Each piece keeps its own slope up to the next one")
    func followsSlopes() {
        let level = piece("Level", x: 0, y: 500)
        #expect(LabelScan(pieces: [
            level, piece("Salt", x: 0, y: 100), piece("1 g", x: 200, y: 110, rise: 10),
        ]).rows.map(\.text) == ["Salt 1 g", "Level"])
        #expect(LabelScan(pieces: [
            level, piece("Salt", x: 0, y: 90, rise: 10), piece("1 g", x: 200, y: 110),
            piece("Flat", x: 0, y: 600),
        ]).rows.map(\.text) == ["Salt 1 g", "Level", "Flat"])
    }

    @Test("A piece joins the one it touches, not text hidden behind it")
    func nearestNeighbour() {
        let scan = LabelScan(pieces: [
            piece("Hidden", x: 0, y: 100), piece("Near", x: 100, y: 111), piece("1 g", x: 220, y: 104),
        ])
        #expect(Set(scan.rows.map(\.text)) == ["Hidden", "Near 1 g"])
    }

    @Test("Overlapping pieces are not one line")
    func overlap() {
        #expect(LabelScan(pieces: [piece("Salt", x: 0, y: 0), piece("1 g", x: 80, y: 0)]).rows.count == 2)
        #expect(LabelScan(pieces: [piece("Salt", x: 0, y: 0), piece("1 g", x: 81, y: 0)]).rows.count == 1)
    }

    @Test("Much smaller print beside a title is another row", arguments: [(36.0, 1), (37, 2)])
    func smallPrint(height: Double, rows: Int) {
        let scan = LabelScan(pieces: [piece("Zinc", x: 0, y: 0, height: height), piece("new", x: 110, y: 0)])
        #expect(scan.rows.count == rows)
    }

    @Test("A piece is placed by the middle of its edges")
    func corners() {
        let piece = RecognizedPiece(
            text: "Zinc",
            confidence: 1,
            left: (CGPoint(x: 10, y: 20), CGPoint(x: 16, y: 28)),
            right: (CGPoint(x: 110, y: 40), CGPoint(x: 116, y: 48))
        )
        #expect(piece.start == CGPoint(x: 13, y: 24))
        #expect(piece.end == CGPoint(x: 113, y: 44))
        #expect(piece.height == 10)
    }

    @Test("A second panel beside the first is another row")
    func separatePanels() {
        let scan = LabelScan(pieces: [
            piece("Vitamin B12", x: 0, y: 100), piece("Capsule shell 500 mg", x: 300, y: 100),
        ])
        #expect(scan.rows.count == 2)
    }

    @Test(
        "A row is only as certain as its least certain piece"
    ) func aRowIsOnlyAsCertainAsItsLeastCertainPiece() {
        let scan = LabelScan(pieces: [
            piece("Salt", x: 0, y: 0),
            RecognizedPiece(
                text: "1 g",
                confidence: 0.2,
                start: CGPoint(x: 120, y: 0),
                end: CGPoint(x: 160, y: 0),
                height: 20
            ),
        ])
        #expect(scan.rows.map(\.confidence) == [0.2])
    }
}
