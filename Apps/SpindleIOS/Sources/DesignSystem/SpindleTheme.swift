import SpindleDomain
import SwiftUI

extension SpindlePillar {
    init(kind: PillarKind) {
        switch kind {
        case .physique: self = .physique
        case .longevity: self = .longevity
        case .strength: self = .strength
        case .consistency: self = .consistency
        case .readiness: self = .readiness
        }
    }

    var kind: PillarKind {
        switch self {
        case .physique: .physique
        case .longevity: .longevity
        case .strength: .strength
        case .consistency: .consistency
        case .readiness: .readiness
        }
    }
}

/// Spindle tokens for app screens. The five dyes mean their pillar and nothing else, so actions, selection
/// and status use ink.
enum SpindlePalette {
    static let canvasPrimary = SpindleColor.ground
    static let surfaceCard = SpindleColor.raised
    static let surfaceSunken = SpindleColor.sunken
    static let strokeSubtle = SpindleColor.hairline
    static let ink = SpindleColor.ink
    static let inkMuted = SpindleColor.inkMuted

    static let physique = SpindleColor.dyes[0]
    static let longevity = SpindleColor.dyes[1]
    static let strength = SpindleColor.dyes[2]
    static let consistency = SpindleColor.dyes[3]
    static let readiness = SpindleColor.dyes[4]
}

enum SpindlePillar: String, CaseIterable, Identifiable, Sendable {
    case physique
    case longevity
    case strength
    case consistency
    case readiness

    var id: String {
        rawValue
    }

    var color: Color {
        switch self {
        case .physique: SpindlePalette.physique
        case .longevity: SpindlePalette.longevity
        case .strength: SpindlePalette.strength
        case .consistency: SpindlePalette.consistency
        case .readiness: SpindlePalette.readiness
        }
    }
}

enum SpindleSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 36
}

enum SpindleRadius {
    static let chip: CGFloat = 12
    static let card: CGFloat = 20
}

enum SpindleMotion {
    static func snappy(sensorySafe: Bool, reduceMotion: Bool) -> Animation? {
        guard !sensorySafe, !reduceMotion else { return nil }
        return .spring(response: 0.28, dampingFraction: 0.9)
    }
}

enum SensorySafePreference {
    static let storageKey = "spindle.design.sensorySafeMode"
}

/// Indigo is the brand's own ground. Cloth is the same system on undyed white, for bright rooms or anyone
/// who reads dark text more easily.
enum SpindleAppearance: String, CaseIterable, Identifiable {
    case indigo
    case cloth
    case system

    static let storageKey = "spindle.design.appearance"

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .indigo: "Indigo"
        case .cloth: "Cloth"
        case .system: "Match iPhone"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .indigo: .dark
        case .cloth: .light
        case .system: nil
        }
    }
}

extension EnvironmentValues {
    @Entry var spindleSensorySafe = false
}
