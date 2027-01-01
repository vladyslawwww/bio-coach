import SpindleDomain
import SwiftUI

extension SpindlePillar {
    init(kind: PillarKind) {
        switch kind {
        case .food: self = .food
        case .movement: self = .movement
        case .strength: self = .strength
        case .mind: self = .mind
        case .sleep: self = .sleep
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

    static let food = SpindleColor.dyes[0]
    static let movement = SpindleColor.dyes[1]
    static let strength = SpindleColor.dyes[2]
    static let mind = SpindleColor.dyes[3]
    static let sleep = SpindleColor.dyes[4]
}

enum SpindlePillar: String, CaseIterable, Identifiable, Sendable {
    case food
    case movement
    case strength
    case mind
    case sleep

    var id: String {
        rawValue
    }

    var color: Color {
        switch self {
        case .food: SpindlePalette.food
        case .movement: SpindlePalette.movement
        case .strength: SpindlePalette.strength
        case .mind: SpindlePalette.mind
        case .sleep: SpindlePalette.sleep
        }
    }
}

enum SpindleSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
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
