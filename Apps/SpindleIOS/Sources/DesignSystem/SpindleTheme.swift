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
    static let canvasPrimary = SpindleTone.ground
    static let surfaceCard = SpindleTone.raised
    static let surfaceSunken = SpindleTone.sunken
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

extension SkyLook {
    static let storageKey = "spindle.design.appearance"
}

extension EnvironmentValues {
    @Entry var spindleSensorySafe = false
}
