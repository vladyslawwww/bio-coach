import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

struct PortableBackupTestSupport {
    let day: Date

    struct Fixture {
        let session: WorkoutSession
        let activity: PlannedActivityBlock
        let planChange: ActivityPlanChange
        let starterWeek: StarterWeek
        let waterLog: WaterIntakeLog
        let supplementLog: SupplementIntakeLog
        let supplementSchedule: SupplementSchedule
        let photoID: UUID
        let reading: BodyMeasurementReading
        let selectedReading: BodyMeasurementReading
        let measurementSchedule: MeasurementCheckInSchedule
        let measurementSelection: MeasurementReadingSelection
    }

    struct Stores {
        let repository: PortableBackupRepository
        let workouts: FileWorkoutSessionRepository
        let plans: ActivityPlanRepository
        let trainingPlan: FileTrainingPlanRepository
        let starterWeeks: FileStarterWeekRepository
        let intake: IntakeDraftStore
        let coachPreferences: CoachPreferenceRepository
        let wellness: WellnessRoutineRepository
        let measurements: MeasurementCheckInRepository
        let photos: LocalProgressPhotoStore
        let userSettings: PortableUserSettingsStore
        let suiteName: String
        let workoutFile: URL
        let planFile: URL
        let trainingPlanFile: URL
        let starterWeekFile: URL
        let intakeFile: URL
        let coachPreferencesFile: URL
        let wellnessFile: URL
        let measurementFile: URL
    }

    private struct TestFiles {
        let workout: URL
        let plan: URL
        let trainingPlan: URL
        let starterWeek: URL
        let intake: URL
        let coachPreferences: URL
        let wellness: URL
        let measurements: URL
        let photos: URL
        let suiteName: String

        init(root: URL) throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            workout = root.appending(path: "workouts.json")
            plan = root.appending(path: "plans.json")
            trainingPlan = root.appending(path: "training-plan.json")
            starterWeek = root.appending(path: "starter-week.json")
            intake = root.appending(path: "intake.json")
            coachPreferences = root.appending(path: "coach-preferences.json")
            wellness = root.appending(path: "wellness.json")
            measurements = root.appending(path: "measurements.json")
            photos = root.appending(path: "photos", directoryHint: .isDirectory)
            suiteName = "PortableBackupTests.\(UUID().uuidString)"
        }
    }
}

extension PortableBackupTestSupport {
    func makeRepository(at root: URL) async throws -> Stores {
        let files = try TestFiles(root: root)
        let workouts = FileWorkoutSessionRepository(file: files.workout)
        let plans = ActivityPlanRepository(file: files.plan)
        let trainingPlan = FileTrainingPlanRepository(file: files.trainingPlan)
        let starterWeeks = FileStarterWeekRepository(file: files.starterWeek)
        let intake = IntakeDraftStore(file: files.intake)
        let coachPreferences = CoachPreferenceRepository(file: files.coachPreferences)
        let wellness = WellnessRoutineRepository(file: files.wellness)
        let measurements = MeasurementCheckInRepository(file: files.measurements)
        let photos = LocalProgressPhotoStore(directory: files.photos)
        let userSettings = PortableUserSettingsStore(suiteName: files.suiteName)
        let repository = PortableBackupRepository(
            workouts: workouts,
            plans: plans,
            trainingPlan: trainingPlan,
            starterWeeks: starterWeeks,
            intake: intake,
            coachPreferences: coachPreferences,
            wellness: wellness,
            measurements: measurements,
            progressPhotos: photos,
            userSettings: userSettings
        )
        return Stores(
            repository: repository,
            workouts: workouts,
            plans: plans,
            trainingPlan: trainingPlan,
            starterWeeks: starterWeeks,
            intake: intake,
            coachPreferences: coachPreferences,
            wellness: wellness,
            measurements: measurements,
            photos: photos,
            userSettings: userSettings,
            suiteName: files.suiteName,
            workoutFile: files.workout,
            planFile: files.plan,
            trainingPlanFile: files.trainingPlan,
            starterWeekFile: files.starterWeek,
            intakeFile: files.intake,
            coachPreferencesFile: files.coachPreferences,
            wellnessFile: files.wellness,
            measurementFile: files.measurements
        )
    }

    func makeTemporaryDirectory(prefix: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "\(prefix)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    func session(id: UUID, startedAt: Date, loadKg: Double) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: loadKg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        return WorkoutSession(id: id, startedAt: startedAt, durationMinutes: 40, sets: [set])
    }

    func trainingSnapshot(preferences: TrainingVenuePreferences) -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: nil,
            historyRevision: nil,
            feedback: .neutral,
            recommendation: nil,
            isSuggestionKept: false,
            monthlyFee: 40,
            venuePreferences: preferences
        )
    }

    func fixedID(_ lastByte: UInt8) -> UUID {
        UUID(uuid: (88, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, lastByte))
    }
}
