import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension AppLaunchScenario {
    var isHealthTab: Bool {
        switch self {
        case .empty, .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
             .intakeSourcesMissing, .intakeSourcesDenied,
             .starterWeek, .starterWeekPlan, .calendarStarterWeek,
             .todayPlannedActivity,
             .populated, .midweekPattern, .lateBedtimeAlert, .shortNightWindDown, .adhdLowEnergy,
             .offline, .error,
             .training, .trainingOffline, .trainingError, .calendarPlan, .calendarActivityReview,
             .calendarOffline,
             .calendarMovementBreaks,
             .calendarRoutinePause,
             .missedSessionRecovery, .planChanged:
            false
        #if DEBUG
            case .releaseProof:
                false
        #endif
        case .healthEmpty, .healthPopulated, .healthPermissionNotDetermined, .healthPermissionDenied,
             .healthNutritionIncomplete,
             .healthOffline, .healthError:
            true
        }
    }

    var simulatesTransientSyncError: Bool {
        self == .healthError
    }

    var bannerMessage: String? {
        switch self {
        case .empty, .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
             .intakeSourcesMissing, .intakeSourcesDenied,
             .starterWeek, .starterWeekPlan, .calendarStarterWeek,
             .todayPlannedActivity,
             .populated, .midweekPattern, .training, .trainingOffline, .trainingError,
             .calendarPlan, .calendarActivityReview,
             .calendarOffline,
             .calendarMovementBreaks,
             .calendarRoutinePause,
             .planChanged,
             .healthEmpty, .healthPopulated, .healthPermissionNotDetermined,
             .healthPermissionDenied, .healthNutritionIncomplete:
            nil
        #if DEBUG
            case .releaseProof:
                "Synthetic release week. Health, calendar, and coach inputs stay in memory."
        #endif
        case .lateBedtimeAlert:
            "A 22:15 wind-down may make tomorrow's workout easier to get to."
        case .shortNightWindDown:
            "One short night. Protect the next wind-down and keep the prescribed workout."
        case .adhdLowEnergy:
            "Low energy day. Protect momentum with a 15-min Minimum Viable Session."
        case .offline, .healthOffline:
            "Offline mode active. Deterministic scores and logging work without AI."
        case .missedSessionRecovery:
            "Offline. Recovery choices use saved plans and your selected availability."
        case .error, .healthError:
            "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }
}
