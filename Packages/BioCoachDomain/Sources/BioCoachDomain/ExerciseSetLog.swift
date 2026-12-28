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

    public let technique: SetTechnique
    public let muscleGroup: MuscleGroup?
    public let isWarmup: Bool
    public let note: String?
    private enum CodingKeys: String, CodingKey {
        case id, exerciseName, exerciseID, machineID, venueID, loadKg, reps, rir
        case mindMuscleConnection, perceivedTension, technique, muscleGroup, isWarmup, note
    }

    public static let maxLoadKg: Double = 2000
    public static let maxReps: Int = 1000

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
        perceivedTension: Int,
        technique: SetTechnique = .straight,
        muscleGroup: MuscleGroup? = nil,
        isWarmup: Bool = false,
        note: String? = nil
    ) throws {
        try Self.validateCore(exerciseName: exerciseName, loadKg: loadKg, reps: reps)
        try Self.validateRatings(rir: rir, mmc: mindMuscleConnection, tension: perceivedTension)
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
        self.technique = technique
        self.muscleGroup = muscleGroup
        self.isWarmup = isWarmup
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = trimmedNote?.isEmpty == true ? nil : trimmedNote
    }

    private static func validateCore(exerciseName: String, loadKg: Double, reps: Int) throws {
        guard !exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DomainValidationError.emptyExerciseName
        }
        guard loadKg.isFinite, loadKg >= 0 else {
            throw DomainValidationError.negativeLoad(loadKg)
        }
        guard reps > 0 else { throw DomainValidationError.nonPositiveReps(reps) }
    }

    private static func validateRatings(rir: Int, mmc: Int, tension: Int) throws {
        guard (0 ... 10).contains(rir) else {
            throw DomainValidationError.outOfRange(field: "rir", value: rir, min: 0, max: 10)
        }
        guard (1 ... 5).contains(mmc) else {
            throw DomainValidationError.outOfRange(
                field: "mindMuscleConnection",
                value: mmc,
                min: 1,
                max: 5
            )
        }
        guard (1 ... 5).contains(tension) else {
            throw DomainValidationError.outOfRange(
                field: "perceivedTension",
                value: tension,
                min: 1,
                max: 5
            )
        }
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
        let isWarmup = try container.decodeIfPresent(Bool.self, forKey: .isWarmup) ?? false
        let note = try container.decodeIfPresent(String.self, forKey: .note)
        try self.init(
            id: id,
            exerciseName: exerciseName,
            exerciseID: container.decodeIfPresent(String.self, forKey: .exerciseID),
            machineID: container.decodeIfPresent(String.self, forKey: .machineID),
            venueID: container.decodeIfPresent(String.self, forKey: .venueID),
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mmc,
            perceivedTension: tension,
            technique: technique,
            muscleGroup: muscleGroup,
            isWarmup: isWarmup,
            note: note
        )
    }

    /// Revises values on a logged set while retaining its technique and source equipment.
    public func revising(
        exerciseName: String,
        loadKg: Double,
        reps: Int,
        rir: Int,
        ratings: (mindMuscleConnection: Int, perceivedTension: Int),
        isWarmup: Bool? = nil,
        note: String? = nil
    ) throws -> Self {
        try Self(
            id: id,
            exerciseName: exerciseName,
            exerciseID: exerciseID,
            machineID: machineID,
            venueID: venueID,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: ratings.mindMuscleConnection,
            perceivedTension: ratings.perceivedTension,
            technique: technique,
            muscleGroup: ExerciseCatalog.match(name: exerciseName)?.primaryMuscle ?? muscleGroup,
            isWarmup: isWarmup ?? self.isWarmup,
            note: note ?? self.note
        )
    }

    /// Hypertrophy stimulus quality (0.0...1.0) favoring 0...3 RIR with high MMC and tension.
    public var stimulusQuality: Double {
        let rirFactor: Double = switch rir {
        case 0 ... 3:
            1.0
        default:
            max(0.2, 1.0 - Double(rir - 3) * 0.25)
        }
        let mmcFactor = Double(mindMuscleConnection) / 5.0
        let tensionFactor = Double(perceivedTension) / 5.0
        return (rirFactor * 0.45) + (mmcFactor * 0.25) + (tensionFactor * 0.30)
    }

    /// Epley estimated 1RM in kilograms (always finite).
    public var estimatedOneRepMaxKg: Double {
        guard reps > 1 else {
            return loadKg
        }
        let value = loadKg * (1.0 + Double(reps) / 30.0)
        return value.isFinite ? value : .greatestFiniteMagnitude
    }

    /// Total set tonnage in kilograms (`loadKg * reps`, always finite).
    public var setVolumeKg: Double {
        let value = loadKg * Double(reps)
        return value.isFinite ? value : .greatestFiniteMagnitude
    }
}
