import CoreGraphics
import CoreText
import Foundation
import ImageIO
import SpindleVision
import Testing
import UniformTypeIdentifiers

/// Runs Apple's recogniser on drawn labels. Loading it can take half a minute, so set `SPINDLE_VISION_OCR=1`.
@Suite("Label reader", .enabled(if: ProcessInfo.processInfo.environment["SPINDLE_VISION_OCR"] != nil))
struct LabelReaderTests {
    private func photo(_ lines: [(text: String, size: CGFloat)], tilt: CGFloat = 0) throws -> Data {
        let context = try #require(CGContext(
            data: nil,
            width: 1200,
            height: 900,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        context.rotate(by: tilt)
        var y: CGFloat = 780
        for line in lines {
            let font = CTFontCreateWithName("Helvetica" as CFString, line.size, nil)
            let text = NSAttributedString(
                string: line.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
            context.textPosition = CGPoint(x: 100, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
            y -= line.size * 1.6
        }
        let data = NSMutableData()
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ))
        CGImageDestinationAddImage(output, image, nil)
        #expect(CGImageDestinationFinalize(output))
        return data as Data
    }

    struct Drawn: Sendable, CustomTestStringConvertible {
        let lines: [(text: String, size: CGFloat)]
        let name: String
        let amount: String
        let unit: String
        var testDescription: String {
            name
        }
    }

    @Test("Reads a drawn label", arguments: [
        Drawn(
            lines: [
                ("OSTROVIT", 50),
                ("Creatine Monohydrate", 90),
                ("Serving size: 5 g", 40),
                ("Net weight 300 g", 40),
            ],
            name: "Creatine",
            amount: "5",
            unit: "g"
        ),
        Drawn(
            lines: [("Witamina D3", 90), ("2000 j.m. w kapsułce", 44), ("120 kapsułek", 40)],
            name: "Vitamin D3",
            amount: "2000",
            unit: "IU"
        ),
        Drawn(
            lines: [("Магній цитрат", 90), ("Дієтична добавка", 44), ("200 мг в 1 таблетці", 44)],
            name: "Magnesium",
            amount: "200",
            unit: "mg"
        ),
    ])
    func readsDrawnLabel(_ drawn: Drawn) async throws {
        for tilt in [0, 0.08] {
            let scan = try await LabelReader().read(photo(drawn.lines, tilt: tilt))
            let rows = scan.rows.map(\.text)
            let label = try #require(SupplementLabel(scan), "\(rows)")
            #expect(label.name == drawn.name)
            #expect(label.amount == drawn.amount, "\(rows)")
            #expect(label.unit == drawn.unit)
        }
    }

    @Test("Data that is not an image is refused") func dataThatIsNotAnImageIsRefused() async {
        await #expect(throws: CocoaError.self) { try await LabelReader().read(Data("text".utf8)) }
    }
}
