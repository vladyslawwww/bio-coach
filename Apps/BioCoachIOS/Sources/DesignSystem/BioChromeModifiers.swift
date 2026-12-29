import SwiftUI

private struct BioCardChromeModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let sunken: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(sunken ? BioColor.surfaceSunken : BioColor.surfaceCard))
            .overlay {
                shape.strokeBorder(
                    sunken ? tint?.opacity(0.18) ?? .clear : BioColor.strokeSubtle,
                    lineWidth: 0.5
                )
            }
    }
}

private struct BioIconBadgeModifier: ViewModifier {
    let color: Color
    @ScaledMetric private var scaledSize: CGFloat

    init(color: Color, baseSize: CGFloat) {
        self.color = color
        _scaledSize = ScaledMetric(wrappedValue: baseSize, relativeTo: .caption)
    }

    func body(content: Content) -> some View {
        let box = min(max(scaledSize, 28), 52)
        content
            .minimumScaleFactor(0.6)
            .frame(width: box, height: box)
            .background(
                RoundedRectangle(cornerRadius: box * 0.30, style: .continuous)
                    .fill(color.opacity(0.14))
            )
            .foregroundStyle(color)
            .clipped()
    }
}

extension View {
    func bioCanvasBackground() -> some View {
        background(BioColor.canvasPrimary.ignoresSafeArea())
    }

    func bioCardChrome(
        radius: CGFloat = BioRadius.card,
        tint: Color? = nil,
        sunken: Bool = false
    ) -> some View {
        modifier(BioCardChromeModifier(radius: radius, tint: tint, sunken: sunken))
    }

    func bioIconBadge(
        color: Color,
        size: CGFloat = 36
    ) -> some View {
        modifier(BioIconBadgeModifier(color: color, baseSize: size))
    }

    @ViewBuilder
    func bioFloatingGlassPill() -> some View {
        #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassEffect(.regular.interactive(), in: .capsule)
            } else {
                padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        #else
            padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
        #endif
    }
}
