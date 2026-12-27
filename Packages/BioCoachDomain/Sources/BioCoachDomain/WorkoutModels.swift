public import Foundation

/// Origin of a synchronized health or workout record for deterministic deduplication.
public enum DataSourceKind: String, Codable, Sendable, CaseIterable {
    case appleHealth
    case appleWatch
    case fitatuViaHealthKit
    case fitatuImport
    case manualEntry
}

/// A single strength training set capturing load, Reps in Reserve, mind-muscle connection, and tension.
public struct ExerciseSetLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let exerciseName: String
    public let loadKg: Double
    public let reps: Int
    /// Reps in Reserve (0 = failure, 5+ = warm-up / very light).
    public let rir: Int
    /// Subjective Mind-Muscle Connection rating (1...5).
    public let mindMuscleConnection: Int
    /// Subjective mechanical tension rating (1...5).
    public let perceivedTension: Int
    /// Hypertrophy set execution modifier (defaults to straight set).
    public let technique: SetTechnique
    /// Optional explicit primary muscle tag; falls back to `ExerciseCatalog` match.
    public let muscleGroup: MuscleGroup?

    private enum CodingKeys: String, CodingKey {
        case id
        case exerciseName
        case loadKg
        case reps
        case rir
        case mindMuscleConnection
        case perceivedTension
        case technique
        case muscleGroup
    }

    public init(
        id: UUID = UUID(),
        exerciseName: String,
        loadKg: Double,
        reps: Int,
        rir: Int,
        mindMuscleConnection: Int,
        perceivedTension: Int,
        technique: SetTechnique = .straight,
        muscleGroup: MuscleGroup? = nil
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
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.technique = technique
        self.muscleGroup = muscleGroup
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let exerciseName = try container.decode(String.self, forKey: .exerciseName)
        let loadKg = try container.decode(Double.self, forKey: .loadKg)
        let reps = try container.decode(Int.self, forKey: .reps)
        let rir = try container.decode(Int.self, forKey: .rir)
        let mmc = try container.decode(Int.self, forKey: .mindMuscleConnection)
        let tension = try container.decode(Int.self, forKey: .perceivedTension)
        let technique = try container.decodeIfPresent(SetTechnique.self, forKey: .technique) ?? .straight
        let muscleGroup = try container.decodeIfPresent(MuscleGroup.self, forKey: .muscleGroup)
        try self.init(
            id: id,
            exerciseName: exerciseName,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mmc,
            perceivedTension: tension,
            technique: technique,
            muscleGroup: muscleGroup
        )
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
