import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

/// Deterministic launch scenarios enabling UAT reviewer agents to jump into any UI state via
/// `--biocoach-scenario <id>` in DEBUG builds without affecting production launches.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case empty
    case intake
    case intakePopulated
    case intakeOffline
    case intakeError
    case intakeComplete
    case intakeSourcesMissing
    case intakeSourcesDenied
    case starterWeek
    case starterWeekPlan
    case calendarStarterWeek
    case todayPlannedActivity
    case populated
    case midweekPattern
    case lateBedtimeAlert
    case shortNightWindDown
    case adhdLowEnergy
    case offline
    case error
    case training
    case trainingOffline
    case trainingError
    case calendarPlan
    case calendarActivityReview
    case calendarOffline
    case calendarMovementBreaks
    case calendarRoutinePause
    case missedSessionRecovery
    case planChanged
    case healthEmpty
    case healthPopulated
    case healthPermissionNotDetermined
    case healthPermissionDenied
    case healthOffline
    case healthError
    case healthNutritionIncomplete

    static let fixtureDate = Date(timeIntervalSince1970: 1_760_000_000)

    static let activityReviewPlan = PlannedActivityBlock(
        id: UUID(uuid: (32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
        activityKind: .gym,
        startDate: fixtureDayStart.addingTimeInterval(12 * 3600),
        endDate: fixtureDayStart.addingTimeInterval(13 * 3600)
    )

    static let activityReviewLifting = ImportedActivity(
        id: UUID(uuid: (32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
        activityKind: .gym,
        startedAt: fixtureDayStart.addingTimeInterval(12 * 3600 + 300),
        durationMinutes: 60,
        source: .appleHealth,
        hasSetDetail: false
    )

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

    /// Returns a launch scenario ONLY when `--biocoach-scenario <id>` is explicitly passed in DEBUG builds.
    /// Production launches always return `nil` so real HealthKit and SwiftData adapters are used.
    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self? {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--biocoach-scenario"),
                arguments.indices.contains(flagIdx + 1),
                let parsed = Self(rawValue: arguments[flagIdx + 1])
            else {
                return nil
            }
            return parsed
        #else
            return nil
        #endif
    }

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

    var initialSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .empty, .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
             .error, .intakeSourcesMissing, .intakeSourcesDenied,
             .starterWeek, .starterWeekPlan, .calendarStarterWeek,
             .todayPlannedActivity,
             .training, .trainingOffline, .trainingError, .calendarPlan, .calendarActivityReview,
             .calendarOffline,
             .calendarMovementBreaks,
             .calendarRoutinePause,
             .missedSessionRecovery,
             .planChanged,
             .healthEmpty, .healthPermissionNotDetermined, .healthPermissionDenied,
             .healthError, .healthNutritionIncomplete:
            []
        case .shortNightWindDown:
            [Self.sampleShortNightSnapshot()]
        case .populated, .lateBedtimeAlert, .adhdLowEnergy, .offline:
            [Self.sampleDashboardSnapshot(lowEnergy: self == .adhdLowEnergy)]
        case .midweekPattern:
            MidweekPatternFixture.snapshots
        case .healthPopulated, .healthOffline:
            [Self.sampleImportedHealthSnapshot()]
        }
    }

    /// Imported HealthKit records staged on the DEBUG fake data source for this scenario.
    var stagedHealthKitSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .healthPopulated, .healthPermissionNotDetermined, .healthOffline, .healthError:
            [Self.sampleImportedHealthSnapshot()]
        case .healthNutritionIncomplete:
            [Self.sampleIncompleteNutritionSnapshot()]
        default:
            []
        }
    }

    static func sampleImportedHealthSnapshot() -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
            steps: 9200,
            activeEnergyKcal: 590,
            sleep: SleepRecord(durationHours: 7.8, bedtimeHour24: 22.4),
            nutrition: DailyNutrition(
                caloriesKcal: 2350,
                proteinGrams: 168,
                carbsGrams: 245,
                fatGrams: 72,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170,
                source: .fitatuViaHealthKit
            ),
            mood: nil,
            heart: HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 65.0),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    private static func sampleIncompleteNutritionSnapshot() -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 1420,
                proteinGrams: 86,
                carbsGrams: 0,
                fatGrams: 0,
                targetCaloriesKcal: 2100,
                targetProteinGrams: 145,
                source: .fitatuViaHealthKit,
                reportedFields: [.calories, .protein]
            ),
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
    }

    private static func sampleDashboardSnapshot(lowEnergy: Bool) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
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
            heart: HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 65.0),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    private static func sampleShortNightSnapshot() -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
            steps: 9200,
            activeEnergyKcal: 590,
            sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22.4),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }
}

extension AppLaunchScenario {
    var initialAuthStatus: HealthAuthorizationStatus {
        switch self {
        case .healthPermissionNotDetermined:
            .notDetermined
        case .healthPermissionDenied, .intakeSourcesDenied:
            .sharingDenied
        default:
            .requestCompleted
        }
    }
}
