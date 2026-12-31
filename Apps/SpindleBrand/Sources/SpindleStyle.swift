import SwiftUI

/// Brand colours. A dye always means its pillar. Actions, text and controls use ink.
enum SpindleColor {
    static let ground = Color("CanvasPrimary")
    static let raised = Color("SurfaceCard")
    static let sunken = Color("SurfaceSunken")
    static let hairline = Color("StrokeSubtle")
    static let ink = Color("Ink")
    static let inkMuted = Color("InkMuted")

    /// Physique, longevity, strength, consistency, readiness. The order never changes.
    static let dyes = [
        Color("PillarPhysique"),
        Color("PillarLongevity"),
        Color("PillarStrength"),
        Color("PillarConsistency"),
        Color("PillarReadiness"),
    ]
    static let strength = Color("PillarStrength")
}

/// Familjen Grotesk Bold for headlines and big numbers. Everything else uses the system font.
enum SpindleType {
    static let fontName = "FamiljenGroteskRoman-Bold"

    /// Sizes scale with the reader's text setting.
    static func display(_ style: Font.TextStyle) -> Font {
        .custom(fontName, size: size(for: style), relativeTo: style)
    }

    /// One big number per screen.
    static let hero = Font.custom(fontName, size: 58, relativeTo: .largeTitle)

    private static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 35
        case .title: 30
        case .title2: 24
        case .title3: 21
        case .subheadline, .callout: 16
        case .footnote, .caption, .caption2: 14
        default: 18
        }
    }
}
