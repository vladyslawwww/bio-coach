import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension AppLaunchScenario {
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

    static func sampleIncompleteNutritionSnapshot() -> DailyHealthSnapshot {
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
}
