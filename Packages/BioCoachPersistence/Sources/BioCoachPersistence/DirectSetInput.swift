public import BioCoachDomain

/// Structured input for direct FitNotes-style set logging and AI harness set mutations.
public struct DirectSetInput: Equatable, Sendable {
    public let exerciseName: String
    public let exerciseID: String?
    public let machineID: String?
    public let venueID: String?
    public let trainingDetails: TrainingSetDetails?
    public let loadKg: Double
    public let reps: Int
    public let rir: Int
    public let mindMuscleConnection: Int
    public let perceivedTension: Int
    public let isWarmup: Bool
    public let note: String?
    public let isMinimumViableSession: Bool

    public init(
        exerciseName: String,
        exerciseID: String? = nil,
        loadKg: Double,
        reps: Int,
        rir: Int = 2,
        mindMuscleConnection: Int = 4,
        perceivedTension: Int = 4,
        isWarmup: Bool = false,
        note: String? = nil,
        isMinimumViableSession: Bool = false,
        machineID: String? = nil,
        venueID: String? = nil,
        trainingDetails: TrainingSetDetails? = nil
    ) {
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
        self.machineID = machineID
        self.venueID = venueID
        self.trainingDetails = trainingDetails
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.isWarmup = isWarmup
        self.note = note
        self.isMinimumViableSession = isMinimumViableSession
    }
}
