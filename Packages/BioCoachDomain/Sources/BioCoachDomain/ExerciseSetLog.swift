public import Foundation

/// A single strength training set capturing load, Reps in Reserve, mind-muscle connection, and tension.
public struct ExerciseSetLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let exerciseName: String
    /// Stable identity derived from the exercise catalog or normalized legacy name.
    public let exerciseID: String?
    /// Equipment actually used for this set, scoped to its venue.
    public let machineID: String?
    public let venueID: String?
    public let loadKg: Double
    public let reps: Int
    /// Reps in Reserve (0 = failure, 5+ = warm-up / very light).
    public let rir: Int
    /// Subjective Mind-Muscle Connection rating (1...5).
    public let mindMuscleConnection: Int
    /// Subjective mechanical tension rating (1...5).
    public let perceivedTension: Int

    public init(
        id: UUID = UUID(),
        exerciseName: String,
        exerciseID: String? = nil,
        machineID: String? = nil,
        venueID: String? = nil,
        loadKg: Double,
        reps: Int,
        rir: Int,
        mindMuscleConnection: Int,
        perceivedTension: Int
    ) throws {
        guard !exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DomainValidationError.emptyExerciseName
        }
        guard loadKg.isFinite, loadKg >= 0 else {
            throw DomainValidationError.negativeLoad(loadKg)
        }
        guard reps > 0 else {
            throw DomainValidationError.nonPositiveReps(reps)
        }
        guard (0 ... 10).contains(rir) else {
            throw DomainValidationError.outOfRange(field: "rir", value: rir, min: 0, max: 10)
        }
        guard (1 ... 5).contains(mindMuscleConnection) else {
            throw DomainValidationError.outOfRange(
                field: "mindMuscleConnection",
                value: mindMuscleConnection,
                min: 1,
                max: 5
            )
        }
        guard (1 ... 5).contains(perceivedTension) else {
            throw DomainValidationError.outOfRange(
                field: "perceivedTension",
                value: perceivedTension,
                min: 1,
                max: 5
            )
        }
        self.id = id
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
        self.machineID = machineID
        self.venueID = venueID
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
    }

    /// Hypertrophy stimulus quality (0.0...1.0) favoring 0...3 RIR with high MMC and tension.
    public var stimulusQuality: Double {
        let rirFactor = rir <= 3 ? 1.0 : max(0.2, 1.0 - Double(rir - 3) * 0.25)
        let mmcFactor = Double(mindMuscleConnection) / 5.0
        let tensionFactor = Double(perceivedTension) / 5.0
        return (rirFactor * 0.45) + (mmcFactor * 0.25) + (tensionFactor * 0.30)
    }

    /// Epley estimated 1RM in kilograms.
    public var estimatedOneRepMaxKg: Double {
        guard reps > 1 else {
            return loadKg
        }
        return loadKg * (1.0 + Double(reps) / 30.0)
    }
}
