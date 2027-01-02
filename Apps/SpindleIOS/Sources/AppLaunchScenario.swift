import Foundation
import SpindleDomain
import SpindleSync

/// Deterministic launch scenarios for autonomous UAT across the day, training, Clew and numbers.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case todayEmpty
    case todayPopulated
    case todaySuggestions
    case todayMilestones
    case todayRecaps
    case todayOffline
    case todayError
    case empty
    case populated
    case offline
    case error
    case clewEmpty
    case clewPattern
    case clewPopulated
    case clewResponding
    case clewInterrupted
    case clewOffline
    case clewError
    case healthEmpty
    case healthPopulated
    case healthOffline
    case healthError
    case foodEmpty
    case foodPopulated
    case foodOffline
    case foodError

    static let fixtureDate = Date(timeIntervalSince1970: 1_760_000_000)

    static var fixtureCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    static var fixtureDayStart: Date {
        fixtureCalendar.startOfDay(for: fixtureDate)
    }

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self? {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--spindle-scenario"),
                arguments.indices.contains(flagIdx + 1),
                let parsed = Self(rawValue: arguments[flagIdx + 1])
            else { return nil }
            return parsed
        #else
            return nil
        #endif
    }

    /// Another time of day for the sky of a scenario, in minutes after midnight.
    static let minute: Double? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard
            current(arguments: arguments) != nil,
            let flag = arguments.firstIndex(of: "--spindle-minute"), arguments.indices.contains(flag + 1)
        else { return nil }
        return Double(arguments[flag + 1])
    }()

    var initialPath: [SpindleRoute] {
        switch self {
        case .todayEmpty, .todayPopulated, .todaySuggestions, .todayOffline, .todayError,
             .foodEmpty, .foodPopulated, .foodOffline, .foodError: []
        case .todayMilestones: [.milestones]
        case .todayRecaps: [.recaps]
        case .empty, .populated, .offline, .error: [.training]
        case .clewEmpty, .clewPattern, .clewPopulated, .clewResponding, .clewInterrupted, .clewOffline,
             .clewError: [.clew]
        case .healthEmpty, .healthPopulated, .healthOffline, .healthError: [.numbers]
        }
    }

    var initialSheet: SpindleSheet? {
        switch self {
        case .foodEmpty, .foodPopulated, .foodOffline, .foodError: .food
        default: nil
        }
    }

    var initialAuthStatus: HealthAuthorizationStatus {
        switch self {
        case .todayOffline, .healthOffline, .offline: .notAvailable
        default: .requestCompleted
        }
    }

    var simulatesTransientSyncError: Bool {
        self == .todayError || self == .healthError || self == .error
    }

    var bannerMessage: String? {
        switch self {
        case .todayOffline, .offline, .clewOffline, .healthOffline, .foodOffline:
            "You are offline. Logging still works."
        case .todayError, .error, .clewError, .healthError:
            HealthStore.appleHealthFailed
        default:
            nil
        }
    }

    var initialSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .todayPopulated, .populated, .healthPopulated, .clewPopulated, .clewResponding,
             .clewInterrupted:
            Self.populatedSnapshots
        case .clewPattern: Self.patternSnapshots
        case .todaySuggestions: Self.habitSnapshots
        case .todayMilestones: Self.milestoneSnapshots
        case .todayRecaps: Self.recapSnapshots
        default:
            []
        }
    }
}
