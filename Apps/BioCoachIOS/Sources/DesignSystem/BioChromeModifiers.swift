import SwiftUI

private struct BioCardChromeModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let sunken: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let baseFill = sunken ? BioColor.surfaceSunken : BioColor.surfaceCard
        let useHairline = colorScheme == .dark || tint != nil
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(baseFill)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(tint.opacity(colorScheme == .dark ? 0.09 : 0.045))
                        }
                    }
            }
            .overlay {
                if useHairline, !sunken {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            tint?.opacity(0.18) ?? BioColor.strokeSubtle,
                            lineWidth: 0.5
                        )
                }
            }
            .shadow(
                color: sunken || colorScheme == .dark
                    ? .clear
                    : Color.black.opacity(0.055),
                radius: sunken || colorScheme == .dark ? 0 : 16,
                x: 0,
                y: sunken || colorScheme == .dark ? 0 : 6
            )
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
