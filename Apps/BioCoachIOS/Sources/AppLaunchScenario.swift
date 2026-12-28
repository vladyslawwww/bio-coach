import BioCoachDomain
import BioCoachSync
import Foundation

/// Deterministic launch scenarios for autonomous UAT across Train, Coach, and Health.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case empty
    case populated
    case offline
    case error
    case coachEmpty
    case coachPopulated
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

    var defaultTab: Int {
        switch self {
        case .coachEmpty, .coachPopulated, .coachOffline, .coachError: 1
        case .healthEmpty, .healthPopulated, .healthOffline, .healthError: 2
        default: 0
        }
    }

    var initialAuthStatus: HealthAuthorizationStatus {
        switch self {
        case .healthOffline, .offline: .notAvailable
        default: .requestCompleted
        }
    }

    var simulatesTransientSyncError: Bool {
        self == .healthError || self == .error
    }

    var bannerMessage: String? {
        switch self {
        case .offline, .coachOffline, .healthOffline:
            "Offline mode. Local training and check-ins still work."
        case .error, .coachError, .healthError:
            "Sync unavailable right now. Local data is safe."
        default:
            nil
        }
    }

    var initialSnapshots: [DailyHealthSnapshot] {
        guard self == .populated || self == .healthPopulated || self == .coachPopulated else {
            return []
        }
        return [
            DailyHealthSnapshot(
                id: Self.fixtureDayId,
                day: Self.fixtureDayStart,
                steps: 9420,
                activeEnergyKcal: 540,
                sleep: SleepRecord(durationHours: 7.6, bedtimeHour24: 22.8),
                nutrition: DailyNutrition(
                    caloriesKcal: 2350,
                    proteinGrams: 175,
                    carbsGrams: 240,
                    fatGrams: 72,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 170,
                    source: .fitatuViaHealthKit
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                workouts: Self.fixtureWorkouts
            ),
        ]
    }

    static var fixtureWorkouts: [WorkoutSession] {
        do {
            let set1 = try ExerciseSetLog(
                exerciseName: "Incline Dumbbell Press",
                exerciseID: "incline_db_press",
                loadKg: 30,
                reps: 10,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4,
                muscleGroup: .chest
            )
            let set2 = try ExerciseSetLog(
                exerciseName: "Lat Pulldown",
                exerciseID: "lat_pulldown",
                loadKg: 65,
                reps: 10,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4,
                muscleGroup: ExerciseCatalog.match(name: "Lat Pulldown")?.primaryMuscle
            )
            return [WorkoutSession(startedAt: Date(), durationMinutes: 35, sets: [set1, set2])]
        } catch {
            return []
        }
    }
}
