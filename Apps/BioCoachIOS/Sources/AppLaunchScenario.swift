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
        switch self {
        case .empty, .populated, .lateBedtimeAlert, .adhdLowEnergy, .offline, .error:
            false
        case .healthEmpty, .healthPopulated, .healthPermissionNotDetermined, .healthPermissionDenied,
             .healthOffline, .healthError:
            true
        }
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
        case .empty, .populated, .healthEmpty, .healthPopulated, .healthPermissionNotDetermined,
             .healthPermissionDenied:
            nil
        case .lateBedtimeAlert:
            "Bedtime after 23:00 raises next-day skip risk. Try a 22:15 wind-down."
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
        case .empty, .error, .healthEmpty, .healthPermissionNotDetermined, .healthPermissionDenied,
             .healthError:
            []
        case .populated, .lateBedtimeAlert, .adhdLowEnergy, .offline:
            [Self.sampleSnapshot(lowEnergy: self == .adhdLowEnergy)]
        case .healthPopulated, .healthOffline:
            [Self.sampleSnapshot(lowEnergy: false)]
        }
    }

    private static func sampleSnapshot(lowEnergy: Bool) -> DailyHealthSnapshot {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        return DailyHealthSnapshot(
            id: "2026-11-28",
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
                targetProteinGrams: 170,
                source: .fitatuViaHealthKit
            ),
            mood: MoodCheckIn(
                moodScore: lowEnergy ? 2 : 4,
                energyScore: lowEnergy ? 2 : 4,
                stressScore: lowEnergy ? 4 : 2
            ),
            heart: HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 65.0)
        )
    }
}
