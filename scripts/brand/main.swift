import AppKit
import SwiftUI

// Draws the app icons and logo files from the same shapes and colours the app uses.
// Run with ./scripts/render-brand.sh.

struct RenderError: Error { let message: String }

struct Palette {
    let dark: Bool

    func color(_ name: String) throws -> (color: Color, hex: String) {
        let file = "Apps/SpindleBrand/Resources/SpindleTokens.xcassets/\(name).colorset/Contents.json"
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file)))
        let entries = (json as? [String: Any])?["colors"] as? [[String: Any]] ?? []
        let entry = entries.first { entry in
            let traits = entry["appearances"] as? [[String: String]] ?? []
            return dark ? traits.map { $0["value"] } == ["dark"] : traits.isEmpty
        }
        let parts = (entry?["color"] as? [String: Any])?["components"] as? [String: String]
        guard
            let values = parts.map({ parts in ["red", "green", "blue"].compactMap { parts[$0] } }),
            values.count == 3 else { throw RenderError(message: "No colour in \(file)") }
        let bytes = values.compactMap { Int($0.replacingOccurrences(of: "0x", with: ""), radix: 16) }
        guard bytes.count == 3 else { throw RenderError(message: "Colour in \(file) is not hexadecimal") }
        let unit = bytes.map { Double($0) / 255 }
        return (
            Color(.sRGB, red: unit[0], green: unit[1], blue: unit[2]),
            "#" + bytes.map { String(format: "%02X", $0) }.joined()
        )
    }
}

let pillars = ["PillarPhysique", "PillarLongevity", "PillarStrength", "PillarConsistency", "PillarReadiness"]

@MainActor
func writeIcon(to file: String, ground: Color?, threads: [Color]) throws {
    let threadViews = threads.enumerated()
        .map { SpindleThread(id: $0.offset, color: $0.element, progress: 1) }
    let view = ZStack {
        if let ground {
            ground
        }
        // Small enough to stay whole inside the round Watch icon.
        SpindleMark(threads: threadViews).frame(width: 700, height: 700)
    }
    .frame(width: 1024, height: 1024)
    let renderer = ImageRenderer(content: view)
    renderer.isOpaque = ground != nil
    guard
        let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw RenderError(message: "Could not draw \(file)") }
    try data.write(to: URL(fileURLWithPath: file))
}

func svgData(_ path: Path) -> String {
    var data = ""
    func add(_ command: String, _ points: CGPoint...) {
        data += command + points.map { String(format: "%.1f %.1f", $0.x, $0.y) }.joined(separator: " ")
    }
    // Path is not a Sequence, so a for loop cannot walk it.
    // swiftformat:disable:next preferForLoop
    path.forEach { element in
        switch element {
        case let .move(to): add("M", to)
        case let .line(to): add("L", to)
        case let .quadCurve(to, control): add("Q", control, to)
        case let .curve(to, first, second): add("C", first, second, to)
        case .closeSubpath: data += "Z"
        }
    }
    return data
}

func writeLogo(to file: String, palette: Palette) throws {
    let rect = CGRect(x: 0, y: 0, width: 240, height: 240)
    var shapes: [(Path, String)] = []
    for (index, name) in pillars.enumerated() {
        let thread = SpindleThreadShape(position: (index, pillars.count), progress: 1).path(in: rect)
        try shapes.append((thread, palette.color(name).hex))
    }
    let body = shapes.map { "  <path fill=\"\($0.1)\" d=\"\(svgData($0.0))\"/>" }.joined(separator: "\n")
    let svg = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 240" role="img" aria-label="Spindle">
    \(body)
    </svg>

    """
    try svg.write(toFile: file, atomically: true, encoding: .utf8)
}

/// The words as outlines, so the banner looks the same where the font is not installed.
func outline(_ text: String, font: CTFont, at origin: CGPoint) -> Path {
    let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
    )
    let path = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
        for index in 0 ..< CTRunGetGlyphCount(run) {
            var glyph = CGGlyph()
            var position = CGPoint.zero
            CTRunGetGlyphs(run, CFRange(location: index, length: 1), &glyph)
            CTRunGetPositions(run, CFRange(location: index, length: 1), &position)
            let place = CGAffineTransform(
                a: 1, b: 0, c: 0, d: -1, tx: origin.x + position.x, ty: origin.y
            )
            if let shape = CTFontCreatePathForGlyph(font, glyph, nil) {
                path.addPath(shape, transform: place)
            }
        }
    }
    return Path(path)
}

func writeBanner(to file: String, palette: Palette) throws {
    let url = URL(fileURLWithPath: "Apps/SpindleBrand/Resources/FamiljenGrotesk-Bold.ttf")
    guard
        let descriptor = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?
            .first
    else { throw RenderError(message: "Could not read \(url.path)") }
    var shapes: [(Path, String)] = []
    for (index, name) in pillars.enumerated() {
        let thread = SpindleThreadShape(position: (index, pillars.count), progress: 1)
            .path(in: CGRect(x: 0, y: 0, width: 190, height: 190))
            .offsetBy(dx: 96, dy: 65)
        try shapes.append((thread, palette.color(name).hex))
    }
    let name = CTFontCreateWithFontDescriptor(descriptor, 132, nil)
    let tagline = CTFontCreateWithFontDescriptor(descriptor, 38, nil)
    try shapes.append((outline("Spindle", font: name, at: CGPoint(x: 350, y: 178)), palette.color("Ink").hex))
    try shapes.append((
        outline("One turn at a time.", font: tagline, at: CGPoint(x: 356, y: 240)),
        palette.color("InkMuted").hex
    ))
    let body = shapes.map { "  <path fill=\"\($0.1)\" d=\"\(svgData($0.0))\"/>" }.joined(separator: "\n")
    let svg = try """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 320" role="img" aria-label="Spindle. One turn at a time.">
      <rect width="1200" height="320" rx="28" fill="\(palette.color("CanvasPrimary").hex)"/>
    \(body)
    </svg>

    """
    try svg.write(toFile: file, atomically: true, encoding: .utf8)
}

let onIndigo = Palette(dark: true)
let onCloth = Palette(dark: false)
let phone = "Apps/BioCoachIOS/Resources/AppIcon.xcassets/AppIcon.appiconset/"
let watch = "Apps/BioCoachWatch/Resources/AppIcon.xcassets/AppIcon.appiconset/"
let dyes = try pillars.map { try onIndigo.color($0).color }
let indigo = try onIndigo.color("CanvasPrimary").color

for folder in [phone, watch] {
    try writeIcon(to: folder + "AppIcon-1024.png", ground: indigo, threads: dyes)
}

try writeIcon(to: phone + "AppIcon-Dark-1024.png", ground: nil, threads: dyes)
let greys = [0.62, 0.78, 0.7, 0.95, 0.82].map { Color(white: $0) }
try writeIcon(to: phone + "AppIcon-Tinted-1024.png", ground: .black, threads: greys)
try writeLogo(to: "docs/assets/spindle-on-indigo.svg", palette: onIndigo)
try writeLogo(to: "docs/assets/spindle-on-cloth.svg", palette: onCloth)
try writeBanner(to: "docs/assets/hero-dark.svg", palette: onIndigo)
try writeBanner(to: "docs/assets/hero-light.svg", palette: onCloth)
