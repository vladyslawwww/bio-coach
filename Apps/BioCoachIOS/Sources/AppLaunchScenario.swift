import BioCoachDomain
import BioCoachSync
import Foundation

/// Deterministic launch scenarios for autonomous UAT across the day, training, Coach and numbers.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case todayEmpty
    case todayPopulated
    case todayOffline
    case todayError
    case empty
    case populated
    case offline
    case error
    case coachEmpty
    case coachPopulated
    case coachResponding
    case coachInterrupted
    case coachOffline
    case coachError
    case healthEmpty
    case healthPopulated
    case healthOffline
    case healthError

    static let fixtureDate = Date(timeIntervalSince1970: 1_760_000_000)

    static var fixtureCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    static var fixtureDayStart: Date {
        fixtureCalendar.startOfDay(for: fixtureDate)
    }

    static var fixtureDayId: String {
        DailyHealthSnapshot.dayIdentifier(for: fixtureDayStart, calendar: fixtureCalendar)
    }

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self? {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--biocoach-scenario"),
                arguments.indices.contains(flagIdx + 1),
                let parsed = Self(rawValue: arguments[flagIdx + 1])
            else { return nil }
            return parsed
        #else
            return nil
        #endif
    }

    var initialPath: [SpindleRoute] {
        switch self {
        case .todayEmpty, .todayPopulated, .todayOffline, .todayError: []
        case .empty, .populated, .offline, .error: [.training]
        case .coachEmpty, .coachPopulated, .coachResponding, .coachInterrupted, .coachOffline,
             .coachError: [.coach]
        case .healthEmpty, .healthPopulated, .healthOffline, .healthError: [.numbers]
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
        case .todayOffline, .offline, .coachOffline, .healthOffline:
            "You are offline. Logging still works."
        case .todayError, .error, .coachError, .healthError:
            HealthStore.appleHealthFailed
        default:
            nil
        }
    }

    var initialSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .todayPopulated, .populated, .healthPopulated, .coachPopulated, .coachResponding,
             .coachInterrupted:
            Self.populatedSnapshots
        default:
            []
        }
    }
}
