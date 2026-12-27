import SwiftUI

enum BioColor {
    static let canvasPrimary = Color("CanvasPrimary")
    static let surfaceCard = Color("SurfaceCard")
    static let surfaceSunken = Color("SurfaceSunken")
    static let strokeSubtle = Color("StrokeSubtle")

    static let physique = Color("PillarPhysique")
    static let longevity = Color("PillarLongevity")
    static let strength = Color("PillarStrength")
    static let consistency = Color("PillarConsistency")
    static let readiness = Color("PillarReadiness")
    static let slateMist = Color("PillarSlateMist")
}

enum BioPillar: String, CaseIterable, Identifiable, Sendable {
    case physique
    case longevity
    case strength
    case consistency
    case readiness

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .physique: "Physique"
        case .longevity: "Longevity"
        case .strength: "Strength"
        case .consistency: "Consistency"
        case .readiness: "Readiness"
        }
    }

    var fullTitle: String {
        switch self {
        case .readiness: "Readiness & Mind"
        default: title
        }
    }

    var systemImage: String {
        switch self {
        case .physique: "figure.strengthtraining.traditional"
        case .longevity: "heart.text.square.fill"
        case .strength: "dumbbell.fill"
        case .consistency: "calendar.badge.checkmark"
        case .readiness: "sparkles"
        }
    }

    var color: Color {
        switch self {
        case .physique: BioColor.physique
        case .longevity: BioColor.longevity
        case .strength: BioColor.strength
        case .consistency: BioColor.consistency
        case .readiness: BioColor.readiness
        }
    }
}

enum BioSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 28
}

enum BioRadius {
    static let chip: CGFloat = 12
    static let button: CGFloat = 15
    static let card: CGFloat = 22
    static let hero: CGFloat = 26
}

enum BioMotion {
    static func calm(sensorySafe: Bool, reduceMotion: Bool) -> Animation? {
        guard !sensorySafe, !reduceMotion else { return nil }
        return .spring(response: 0.42, dampingFraction: 0.86)
    }

    static func snappy(sensorySafe: Bool, reduceMotion: Bool) -> Animation? {
        guard !sensorySafe, !reduceMotion else { return nil }
        return .spring(response: 0.28, dampingFraction: 0.82)
    }
}

enum SensorySafePreference {
    static let storageKey = "biocoach.design.sensorySafeMode"
}

extension EnvironmentValues {
    @Entry var bioSensorySafe = false
}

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
        frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                    .fill(color.opacity(0.14))
            )
            .foregroundStyle(color)
    }

    @ViewBuilder
    func bioFloatingGlassPill() -> some View {
        if #available(iOS 26.0, *) {
            padding(.horizontal, 12)
                .padding(.vertical, 8)
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
        }
    }
}
