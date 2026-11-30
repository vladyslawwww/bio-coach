public import BioCoachDomain
public import Foundation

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
        userSettings: PortableUserSettingsStore = .local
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
            progressPhotos: LocalProgressPhotoStore.local
        )
    }
}

extension PortableBackupRepository {
    func copy(
        _ value: TrainingPlanSnapshot,
        venuePreferences: TrainingVenuePreferences?
    ) -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: value.lastSessionID,
            historyRevision: value.historyRevision,
            feedback: value.feedback,
            recommendation: value.recommendation,
            isSuggestionKept: value.isSuggestionKept,
            monthlyFee: value.monthlyFee,
            venuePreferences: venuePreferences,
            pendingConcern: value.pendingConcern,
            concernDecision: value.concernDecision,
            concernDecisionDate: value.concernDecisionDate,
            coachingTrial: value.coachingTrial,
            goalConfiguration: value.goalConfiguration,
            goalStrategyState: value.goalStrategyState
        )
    }

    func emptyTrainingPlan() -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: nil,
            historyRevision: nil,
            feedback: .neutral,
            recommendation: nil,
            isSuggestionKept: false,
            monthlyFee: 0
        )
    }

    func portablePlan(_ plan: PlannedActivityBlock) -> PlannedActivityBlock {
        PlannedActivityBlock(
            id: plan.id,
            activityKind: plan.activityKind,
            startDate: plan.startDate,
            endDate: plan.endDate,
            createdAt: plan.createdAt,
            customCommitmentID: plan.customCommitmentID,
            customTitle: plan.customTitle,
            customCriteria: plan.customCriteria,
            customAvailabilityStartMinute: plan.customAvailabilityStartMinute,
            customAvailabilityEndMinute: plan.customAvailabilityEndMinute
        )
    }

    func portableMachine(_ machine: GymMachineProfile) -> GymMachineProfile {
        GymMachineProfile(
            id: machine.id,
            name: machine.name,
            description: machine.description,
            exerciseName: machine.exerciseName,
            exerciseID: machine.exerciseID,
            movementGroup: machine.movementGroup
        )
    }

    func portablePlanChange(_ change: ActivityPlanChange) -> ActivityPlanChange {
        ActivityPlanChange(
            id: change.id,
            planID: change.planID,
            before: portablePlan(change.before),
            after: change.after.map(portablePlan),
            reason: change.reason,
            changedAt: change.changedAt,
            undoesChangeID: change.undoesChangeID
        )
    }

    func portableVenue(_ venue: TrainingVenueProfile) -> TrainingVenueProfile {
        TrainingVenueProfile(
            id: venue.id,
            name: venue.name,
            equipment: venue.equipment,
            equipmentCategory: venue.equipmentCategory,
            machines: [],
            swapPreferences: venue.swapPreferences ?? []
        )
    }

    func record(
        _ id: String,
        _ category: PortableBackup.Category,
        revision: Int,
        updatedAt: Date,
        payload: some Encodable,
        photos: [PortableBackup.PhotoClass: Data] = [:]
    ) throws -> PortableBackup.Record {
        let data = try Self.encoder.encode(payload)
        return try PortableBackup.Record(
            id: id,
            category: category,
            revision: revision,
            updatedAt: updatedAt,
            fields: ["payload": data.base64EncodedString()],
            photos: photos
        )
    }

    func decode<T: Decodable>(_ record: PortableBackup.Record, as type: T.Type) throws -> T {
        guard let encoded = record.fields["payload"], let data = Data(base64Encoded: encoded) else {
            throw PortableBackupError.invalidRecord
        }
        return try Self.decoder.decode(type, from: data)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func key(_ record: PortableBackup.Record) -> String {
        "\(record.category.rawValue):\(record.id)"
    }

    static func importOrder(_ left: PortableBackup.Record, _ right: PortableBackup.Record) -> Bool {
        func priority(_ record: PortableBackup.Record) -> Int {
            switch record.category {
            case .profile: 0
            case .settings: 1
            case .gyms: 2
            case .equipment: record.id.hasPrefix("machine-photo:") ? 4 : 3
            case .exercises: 5
            case .plans: record.id.hasPrefix("change:") ? 7 : 6
            case .logs:
                if record.id.hasPrefix("measurement-selection:") {
                    10
                } else if record.id.hasPrefix("progress-photo:") {
                    9
                } else if record.id.hasPrefix("measurement:") {
                    8
                } else {
                    7
                }
            }
        }
        let leftPriority = priority(left)
        let rightPriority = priority(right)
        return leftPriority == rightPriority ? key(left) < key(right) : leftPriority < rightPriority
    }

    static func revision(_ date: Date) -> Int {
        let seconds = date.timeIntervalSince1970
        guard seconds.isFinite else { return 0 }
        return Int(min(9_000_000_000_000_000_000, max(0, seconds)))
    }
}

struct PortableMachine: Codable {
    let venueID: String
    let machine: GymMachineProfile
}

struct PortableMachinePhotoReference: Codable {
    let venueID: String
    let machineID: String
}

struct PortableProgressPhotoReference: Codable {
    let checkInID: UUID
    let photoID: UUID
    let capturedAt: Date
}

struct PortableMeasurementSchedule: Codable {
    let weekdays: [Int]
    let minuteOfDay: Int
    let includesProgressPhoto: Bool

    init(_ schedule: MeasurementCheckInSchedule) {
        weekdays = schedule.weekdays.sorted()
        minuteOfDay = schedule.minuteOfDay
        includesProgressPhoto = schedule.includesProgressPhoto
    }
}

struct PortableTrainingVenueSettings: Codable {
    let defaultMembershipID: String?
    let defaultVenueID: String?
    let explorationFrequencySessions: Int
    let suggestsTrials: Bool
    let adaptsToVenueEquipment: Bool
    let preferredDemoSources: [String]?

    init(_ preferences: TrainingVenuePreferences) {
        defaultMembershipID = preferences.defaultMembershipID
        defaultVenueID = preferences.defaultVenueID
        explorationFrequencySessions = preferences.explorationFrequencySessions
        suggestsTrials = preferences.suggestsTrials
        adaptsToVenueEquipment = preferences.adaptsToVenueEquipment
        preferredDemoSources = preferences.preferredDemoSources
    }
}

struct PortableManualDailyCheckIn: Codable, Equatable {
    let id: String
    let day: Date
    let sleep: SleepRecord?
    let nutrition: PortableManualNutrition?
    let mood: MoodCheckIn?

    init(_ snapshot: DailyHealthSnapshot) {
        id = snapshot.id
        day = snapshot.day
        sleep = snapshot.sleep
        nutrition = snapshot.nutrition.flatMap { value in
            value.source == .manualEntry ? PortableManualNutrition(value) : nil
        }
        mood = snapshot.mood
    }
}

struct PortableManualNutrition: Codable, Equatable {
    let caloriesKcal: Int
    let proteinGrams: Double
    let carbsGrams: Double
    let fatGrams: Double
    let targetCaloriesKcal: Int
    let targetProteinGrams: Double
    let reportedFields: [NutritionField]

    init(_ nutrition: DailyNutrition) {
        caloriesKcal = nutrition.caloriesKcal
        proteinGrams = nutrition.proteinGrams
        carbsGrams = nutrition.carbsGrams
        fatGrams = nutrition.fatGrams
        targetCaloriesKcal = nutrition.targetCaloriesKcal
        targetProteinGrams = nutrition.targetProteinGrams
        reportedFields = nutrition.reportedFields.sorted { $0.rawValue < $1.rawValue }
    }

    func restored() -> DailyNutrition {
        DailyNutrition(
            caloriesKcal: caloriesKcal,
            proteinGrams: proteinGrams,
            carbsGrams: carbsGrams,
            fatGrams: fatGrams,
            targetCaloriesKcal: targetCaloriesKcal,
            targetProteinGrams: targetProteinGrams,
            source: .manualEntry,
            reportedFields: Set(reportedFields)
        )
    }
}
