import Foundation

/// Adapts the allowlisted portable format to the same local repositories used by iPhone flows.
public actor PortableBackupRepository {
    let healthSnapshots: any HealthSnapshotRepositoryProtocol
    let workouts: any WorkoutSessionRepositoryProtocol
    let plans: ActivityPlanRepository
    let trainingPlan: any TrainingPlanRepositoryProtocol
    let starterWeeks: any StarterWeekRepositoryProtocol
    let intake: IntakeDraftStore
    let coachPreferences: CoachPreferenceRepository
    let wellness: any WellnessRoutineRepositoryProtocol
    let measurements: any MeasurementCheckInStoring
    let progressPhotos: LocalProgressPhotoStore
    let userSettings: PortableUserSettingsStore
    let progressGoals: ProgressGoalRepository

    public init(
        healthSnapshots: any HealthSnapshotRepositoryProtocol,
        workouts: any WorkoutSessionRepositoryProtocol,
        plans: ActivityPlanRepository,
        trainingPlan: any TrainingPlanRepositoryProtocol,
        starterWeeks: any StarterWeekRepositoryProtocol = FileStarterWeekRepository.local,
        intake: IntakeDraftStore,
        coachPreferences: CoachPreferenceRepository = .local,
        wellness: any WellnessRoutineRepositoryProtocol,
        measurements: any MeasurementCheckInStoring,
        progressPhotos: LocalProgressPhotoStore,
        userSettings: PortableUserSettingsStore = .local,
        progressGoals: ProgressGoalRepository = ProgressGoalRepository()
    ) {
        self.healthSnapshots = healthSnapshots
        self.workouts = workouts
        self.plans = plans
        self.trainingPlan = trainingPlan
        self.starterWeeks = starterWeeks
        self.intake = intake
        self.coachPreferences = coachPreferences
        self.wellness = wellness
        self.measurements = measurements
        self.progressPhotos = progressPhotos
        self.userSettings = userSettings
        self.progressGoals = progressGoals
    }

    public static func local(
        healthSnapshots: any HealthSnapshotRepositoryProtocol
    ) -> PortableBackupRepository {
        let root = URL.applicationSupportDirectory.appending(path: "BioCoach")
        return PortableBackupRepository(
            healthSnapshots: healthSnapshots,
            workouts: FileWorkoutSessionRepository(file: root.appending(path: "workouts.json")),
            plans: .local,
            trainingPlan: FileTrainingPlanRepository(file: root.appending(path: "training-plan.json")),
            starterWeeks: FileStarterWeekRepository.local,
            intake: .local,
            coachPreferences: .local,
            wellness: WellnessRoutineRepository.local,
            measurements: MeasurementCheckInRepository.local,
            progressPhotos: LocalProgressPhotoStore.local,
            progressGoals: .local
        )
    }
}
