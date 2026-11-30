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

/// A gym or home workout session, including ADHD-friendly Minimum Viable Sessions.
public struct WorkoutSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let durationMinutes: Int
    public let sets: [ExerciseSetLog]
    /// True when the user showed up for a short low-friction session to preserve momentum.
    public let isMinimumViableSession: Bool
    /// True when the workout took place at the gym and counts toward monthly gym ROI.
    public let isGymVisit: Bool
    /// Configured venue used for this visit, when captured.
    public let venueID: String?
    /// Memberships the user confirmed were eligible for this completed visit.
    public let confirmedEligibleMembershipIDs: [String]
    /// True when the user deliberately shortened the active session to fit available time.
    public let isShortened: Bool
    public let source: DataSourceKind

    private enum CodingKeys: String, CodingKey {
        case id
        case startedAt
        case durationMinutes
        case sets
        case isMinimumViableSession
        case isGymVisit
        case venueID
        case confirmedEligibleMembershipIDs
        case isShortened
        case source
    }

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        durationMinutes: Int,
        sets: [ExerciseSetLog],
        isMinimumViableSession: Bool = false,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        confirmedEligibleMembershipIDs: [String] = [],
        isShortened: Bool = false,
        source: DataSourceKind = .manualEntry
    ) {
        self.id = id
        self.startedAt = startedAt
        self.durationMinutes = max(1, durationMinutes)
        self.sets = sets
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        self.venueID = venueID
        self.confirmedEligibleMembershipIDs = confirmedEligibleMembershipIDs
        self.isShortened = isShortened
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        durationMinutes = try max(1, container.decode(Int.self, forKey: .durationMinutes))
        sets = try container.decode([ExerciseSetLog].self, forKey: .sets)
        isMinimumViableSession = try container.decode(Bool.self, forKey: .isMinimumViableSession)
        isGymVisit = try container.decodeIfPresent(Bool.self, forKey: .isGymVisit) ?? true
        venueID = try container.decodeIfPresent(String.self, forKey: .venueID)
        confirmedEligibleMembershipIDs = try container.decodeIfPresent(
            [String].self,
            forKey: .confirmedEligibleMembershipIDs
        ) ?? []
        isShortened = try container.decodeIfPresent(Bool.self, forKey: .isShortened) ?? false
        source = try container.decode(DataSourceKind.self, forKey: .source)
    }

    public var averageStimulusQuality: Double {
        guard !sets.isEmpty else {
            return 0
        }
        let total = sets.reduce(0.0) { $0 + $1.stimulusQuality }
        return total / Double(sets.count)
    }

    /// Strict chronological ordering with deterministic UUID tie-break for equal start times.
    public static func chronologicalOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        (lhs.startedAt, lhs.id.uuidString) < (rhs.startedAt, rhs.id.uuidString)
    }
}

/// Typed validation errors for domain invariants.
public enum DomainValidationError: Error, Equatable, Sendable {
    case emptyExerciseName
    case emptyRecoveryReminderAction
    case negativeLoad(Double)
    case nonPositiveReps(Int)
    case outOfRange(field: String, value: Int, min: Int, max: Int)
    case invalidNutritionTargetAgreement
    case nonPositiveAmount(Int)
    case emptyRoutineAnchorID
    case emptySupplementName
    case emptySupplementAmount
    case invalidScheduledMinute(Int)
    case incompleteSupplementProposal
    case waterRoutineNotConfigured
    case supplementScheduleNotConfigured
    case supplementProposalNotFound
    case staleSupplementProposal
    case invalidRoutinePauseRange
    case incompleteRoutinePauseProposal
    case routinePauseProposalNotFound
    case invalidMeasurementSchedule
    case invalidBodyMeasurement
    case invalidMeasurementSelection
    case invalidMembershipEvidence
    case invalidVenueBookingIdentity
}
