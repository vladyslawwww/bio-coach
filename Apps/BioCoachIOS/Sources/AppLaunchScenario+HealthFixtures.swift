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
        #if DEBUG
            case .releaseProof:
                []
        #endif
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
        #if DEBUG
            case .releaseProof:
                Self.releaseProofSnapshots
        #endif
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

    #if DEBUG
        static var releaseProofSnapshots: [DailyHealthSnapshot] {
            (0 ... 6).compactMap { offset in
                guard let day = fixtureCalendar.date(byAdding: .day, value: offset, to: releaseProofWeekStart)
                else { return nil }
                let nutrition = offset == 3 ? nil : DailyNutrition(
                    caloriesKcal: 2200 + offset * 40,
                    proteinGrams: 145 + Double(offset * 3),
                    carbsGrams: 230,
                    fatGrams: 70,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 170
                )
                return DailyHealthSnapshot(
                    id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: fixtureCalendar),
                    day: day,
                    steps: 7000 + offset * 350,
                    activeEnergyKcal: 410 + offset * 25,
                    sleep: SleepRecord(durationHours: 6.8 + Double(offset % 3) * 0.3, bedtimeHour24: 22.8),
                    nutrition: nutrition,
                    mood: MoodCheckIn(moodScore: 4, energyScore: offset == 2 ? 2 : 3, stressScore: 2),
                    heart: HeartMetrics(restingHeartRateBpm: 56, hrvMilliseconds: 61),
                    hasMeasuredSteps: true,
                    hasMeasuredActiveEnergy: true
                )
            }
        }
    #endif
}
