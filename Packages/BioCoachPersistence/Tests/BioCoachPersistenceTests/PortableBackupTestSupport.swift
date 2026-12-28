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
        let manualDailyCheckIn: DailyHealthSnapshot
    }

    struct Stores {
        let repository: PortableBackupRepository
        let healthSnapshots: SwiftDataHealthSnapshotRepository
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
        let healthFile: URL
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
        let health: URL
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
            health = root.appending(path: "health-checkins.sqlite")
            photos = root.appending(path: "photos", directoryHint: .isDirectory)
            suiteName = "PortableBackupTests.\(UUID().uuidString)"
        }
    }

    private struct Repositories {
        let portableBackup: PortableBackupRepository
        let healthSnapshots: SwiftDataHealthSnapshotRepository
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
    }
}

extension PortableBackupTestSupport {
    func makeRepository(at root: URL) async throws -> Stores {
        let files = try TestFiles(root: root)
        let repositories = try await makeRepositories(for: files)
        return Stores(
            repository: repositories.portableBackup,
            healthSnapshots: repositories.healthSnapshots,
            workouts: repositories.workouts,
            plans: repositories.plans,
            trainingPlan: repositories.trainingPlan,
            starterWeeks: repositories.starterWeeks,
            intake: repositories.intake,
            coachPreferences: repositories.coachPreferences,
            wellness: repositories.wellness,
            measurements: repositories.measurements,
            photos: repositories.photos,
            userSettings: repositories.userSettings,
            suiteName: files.suiteName,
            workoutFile: files.workout,
            planFile: files.plan,
            trainingPlanFile: files.trainingPlan,
            starterWeekFile: files.starterWeek,
            intakeFile: files.intake,
            coachPreferencesFile: files.coachPreferences,
            wellnessFile: files.wellness,
            measurementFile: files.measurements,
            healthFile: files.health
        )
    }

    private func makeRepositories(for files: TestFiles) async throws -> Repositories {
        let healthContainer = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: files.health)
        let healthSnapshots = SwiftDataHealthSnapshotRepository(modelContainer: healthContainer)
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
            healthSnapshots: healthSnapshots,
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
        return Repositories(
            portableBackup: repository,
            healthSnapshots: healthSnapshots,
            workouts: workouts,
            plans: plans,
            trainingPlan: trainingPlan,
            starterWeeks: starterWeeks,
            intake: intake,
            coachPreferences: coachPreferences,
            wellness: wellness,
            measurements: measurements,
            photos: photos,
            userSettings: userSettings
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
