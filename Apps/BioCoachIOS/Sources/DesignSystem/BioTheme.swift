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
    static let button: CGFloat = 14
    static let card: CGFloat = 20
    static let hero: CGFloat = 24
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

struct BioPrimaryButtonStyle: ButtonStyle {
    let accent: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(accent: Color = BioColor.strength) {
        self.accent = accent
    }

    func makeBody(configuration: Configuration) -> some View {
        let activeFill = isEnabled ? accent : BioColor.slateMist.opacity(0.45)
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, BioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: BioRadius.button, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [activeFill, activeFill.opacity(0.86)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .scaleEffect(
                configuration.isPressed && !sensorySafe && !reduceMotion ? 0.98 : 1.0
            )
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(
                BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

struct BioSecondaryButtonStyle: ButtonStyle {
    let accent: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(accent: Color = BioColor.strength) {
        self.accent = accent
    }

    func makeBody(configuration: Configuration) -> some View {
        let tint = isEnabled ? accent : BioColor.slateMist
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.horizontal, BioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: BioRadius.button, style: .continuous)
                    .fill(tint.opacity(0.10))
            }
            .overlay {
                RoundedRectangle(cornerRadius: BioRadius.button, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 1)
            }
            .scaleEffect(
                configuration.isPressed && !sensorySafe && !reduceMotion ? 0.985 : 1.0
            )
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(
                BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

private struct BioCardChromeModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let sunken: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let baseFill = sunken ? BioColor.surfaceSunken : BioColor.surfaceCard
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(baseFill)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [tint.opacity(0.08), tint.opacity(0.02)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        tint?.opacity(0.22) ?? BioColor.strokeSubtle,
                        lineWidth: 0.75
                    )
            }
            .shadow(
                color: sunken
                    ? .clear
                    : Color.black.opacity(colorScheme == .dark ? 0.24 : 0.045),
                radius: sunken ? 0 : 12,
                x: 0,
                y: sunken ? 0 : 4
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
}
