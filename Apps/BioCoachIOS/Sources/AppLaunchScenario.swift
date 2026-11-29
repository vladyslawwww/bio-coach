import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

/// Deterministic launch scenarios enabling UAT reviewer agents to jump into any UI state via
/// `--biocoach-scenario <id>` in DEBUG builds without brittle manual setup.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case empty
    case populated
    case lateBedtimeAlert
    case adhdLowEnergy
    case offline
    case error
    case training
    case trainingOffline
    case trainingError
    case calendarPlan
    case calendarOffline
    case healthEmpty
    case healthPopulated
    case healthPermissionNotDetermined
    case healthPermissionDenied
    case healthOffline
    case healthError

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--biocoach-scenario"),
                arguments.indices.contains(flagIdx + 1),
                let parsed = Self(rawValue: arguments[flagIdx + 1])
            else {
                return .empty
            }
            return parsed
        #else
            return .empty
        #endif
    }

    var isHealthTab: Bool {
        rawValue.hasPrefix("health")
    }

    var initialAuthStatus: HealthAuthorizationStatus {
        switch self {
        case .empty, .healthPermissionNotDetermined:
            .notDetermined
        case .healthPermissionDenied:
            .sharingDenied
        default:
            .sharingAuthorized
        }
    }

    var bannerMessage: String? {
        switch self {
        case .empty, .populated, .training, .trainingOffline, .trainingError, .calendarPlan, .calendarOffline,
             .healthEmpty, .healthPopulated, .healthPermissionNotDetermined, .healthPermissionDenied:
            nil
        case .lateBedtimeAlert:
            "A 22:15 wind-down may make tomorrow's workout easier to get to."
        case .adhdLowEnergy:
            "Low energy day. Protect momentum with a 15-min Minimum Viable Session."
        case .offline, .healthOffline:
            "Offline mode active. Deterministic scores and logging work without AI."
        case .error, .healthError:
            "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }

    var initialSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .empty, .error, .training, .trainingOffline, .trainingError, .calendarPlan, .calendarOffline,
             .healthEmpty, .healthPermissionNotDetermined, .healthPermissionDenied, .healthError:
            []
        case .lateBedtimeAlert:
            (0 ..< 7).map { dayOffset in
                Self.sampleSnapshot(
                    lowEnergy: dayOffset.isMultiple(of: 2),
                    dayOffset: dayOffset,
                    didTrain: dayOffset.isMultiple(of: 2)
                )
            }
        case .populated, .adhdLowEnergy, .offline, .healthPopulated, .healthOffline:
            [Self.sampleSnapshot(lowEnergy: self == .adhdLowEnergy)]
        }
    }

    private static func sampleSnapshot(
        lowEnergy: Bool,
        dayOffset: Int = 0,
        didTrain: Bool = false
    ) -> DailyHealthSnapshot {
        let day = Date(timeIntervalSince1970: 1_760_000_000 + Double(dayOffset) * 86400)
        let workouts = didTrain ? [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [])] : []
        return DailyHealthSnapshot(
            id: "2026-11-\(21 + dayOffset)",
            day: day,
            steps: lowEnergy ? 4200 : 9200,
            activeEnergyKcal: lowEnergy ? 280 : 590,
            sleep: SleepRecord(durationHours: lowEnergy ? 5.8 : 7.8, bedtimeHour24: lowEnergy ? 24.0 : 22.4),
            nutrition: DailyNutrition(
                caloriesKcal: 2350,
                proteinGrams: 168,
                carbsGrams: 245,
                fatGrams: 72,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170
            ),
            mood: MoodCheckIn(
                moodScore: lowEnergy ? 2 : 4,
                energyScore: lowEnergy ? 2 : 4,
                stressScore: lowEnergy ? 4 : 2
            ),
            workouts: workouts
        )
    }
}
