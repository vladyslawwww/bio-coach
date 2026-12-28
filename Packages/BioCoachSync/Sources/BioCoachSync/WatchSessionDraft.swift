public import BioCoachDomain
public import Foundation

/// Typed failures for Apple Watch set capture and session transfer.
public enum WatchCaptureError: Error, Equatable, Sendable {
    case setNotFound(UUID)
    case emptySession
    case noActiveDraft
    case unsupportedSchema(Int)
    case invalidPayload
    case entryNotReopenable(UUID)
}

/// Raw wrist input for one set before domain validation.
public struct WatchSetInput: Equatable, Sendable {
    public let exerciseName: String
    public let loadKg: Double
    public let reps: Int
    public let rir: Int
    public let mindMuscleConnection: Int
    public let perceivedTension: Int
    public let technique: SetTechnique

    public init(
        exerciseName: String,
        loadKg: Double,
        reps: Int,
        rir: Int,
        mindMuscleConnection: Int,
        perceivedTension: Int,
        technique: SetTechnique = .straight
    ) {
        self.exerciseName = exerciseName
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.technique = technique
    }

    func makeSet(id: UUID) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            id: id,
            exerciseName: exerciseName,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mindMuscleConnection,
            perceivedTension: perceivedTension,
            technique: technique
        )
    }
}

/// A session being captured on the wrist. Persisted after every change so a dropped
/// connection, relaunch, or crash never loses logged sets.
public struct WatchSessionDraft: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let startedAt: Date
    public let isMinimumViableSession: Bool
    public private(set) var sets: [ExerciseSetLog]

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        isMinimumViableSession: Bool = false,
        sets: [ExerciseSetLog] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.isMinimumViableSession = isMinimumViableSession
        self.sets = sets
    }

    @discardableResult
    public mutating func addSet(_ input: WatchSetInput, id: UUID = UUID()) throws -> ExerciseSetLog {
        let set = try input.makeSet(id: id)
        sets.append(set)
        return set
    }

    public mutating func updateSet(id: UUID, with input: WatchSetInput) throws {
        guard let index = sets.firstIndex(where: { $0.id == id }) else {
            throw WatchCaptureError.setNotFound(id)
        }
        sets[index] = try input.makeSet(id: id)
    }

    public mutating func deleteSet(id: UUID) throws {
        guard let index = sets.firstIndex(where: { $0.id == id }) else {
            throw WatchCaptureError.setNotFound(id)
        }
        sets.remove(at: index)
    }

    /// Freezes the draft into an immutable transfer envelope keyed by the stable session ID.
    public func completed(endedAt: Date) throws -> WatchSessionEnvelope {
        guard !sets.isEmpty else {
            throw WatchCaptureError.emptySession
        }
        let seconds = max(0, endedAt.timeIntervalSince(startedAt))
        let session = WorkoutSession(
            id: id,
            startedAt: startedAt,
            durationMinutes: Int((seconds / 60).rounded(.up)),
            sets: sets,
            isMinimumViableSession: isMinimumViableSession,
            source: .appleWatch
        )
        return WatchSessionEnvelope(session: session, completedAt: endedAt)
    }
}

/// Versioned wire payload for a completed Watch session. The session ID is the idempotency key.
public struct WatchSessionEnvelope: Codable, Equatable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let session: WorkoutSession
    public let completedAt: Date

    public var id: UUID {
        session.id
    }

    public init(
        session: WorkoutSession,
        completedAt: Date,
        schemaVersion: Int = Self.currentSchemaVersion
    ) {
        self.schemaVersion = schemaVersion
        self.session = session
        self.completedAt = completedAt
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// Decodes and re-validates every set so a corrupt or tampered payload is rejected.
    public static func decode(_ data: Data) throws -> Self {
        let envelope: Self
        do {
            envelope = try JSONDecoder().decode(Self.self, from: data)
        } catch {
            throw WatchCaptureError.invalidPayload
        }
        guard envelope.schemaVersion == currentSchemaVersion else {
            throw WatchCaptureError.unsupportedSchema(envelope.schemaVersion)
        }
        guard envelope.session.source == .appleWatch, !envelope.session.sets.isEmpty else {
            throw WatchCaptureError.invalidPayload
        }
        for set in envelope.session.sets {
            do {
                _ = try ExerciseSetLog(
                    id: set.id,
                    exerciseName: set.exerciseName,
                    loadKg: set.loadKg,
                    reps: set.reps,
                    rir: set.rir,
                    mindMuscleConnection: set.mindMuscleConnection,
                    perceivedTension: set.perceivedTension
                )
            } catch {
                throw WatchCaptureError.invalidPayload
            }
        }
        return envelope
    }
}

/// Wrist form state: Digital Crown friendly increments and clamped ranges, no validation logic duplicated.
public struct WatchSetFormState: Equatable, Sendable {
    public static let loadStepKg = 2.5
    public static let maxLoadKg = 500.0
    public static let maxReps = 50

    public var exerciseName: String
    public private(set) var loadKg: Double
    public private(set) var reps: Int
    public private(set) var rir: Int
    public private(set) var mindMuscleConnection: Int
    public private(set) var perceivedTension: Int
    public var technique: SetTechnique

    public init(
        exerciseName: String = "Bench Press",
        loadKg: Double = 20,
        reps: Int = 8,
        rir: Int = 2,
        mindMuscleConnection: Int = 3,
        perceivedTension: Int = 3,
        technique: SetTechnique = .straight
    ) {
        self.exerciseName = exerciseName
        self.loadKg = Self.clampLoad(loadKg)
        self.reps = min(max(reps, 1), Self.maxReps)
        self.rir = min(max(rir, 0), 10)
        self.mindMuscleConnection = min(max(mindMuscleConnection, 1), 5)
        self.perceivedTension = min(max(perceivedTension, 1), 5)
        self.technique = technique
    }

    public init(editing set: ExerciseSetLog) {
        self.init(
            exerciseName: set.exerciseName,
            loadKg: set.loadKg,
            reps: set.reps,
            rir: set.rir,
            mindMuscleConnection: set.mindMuscleConnection,
            perceivedTension: set.perceivedTension,
            technique: set.technique
        )
    }

    public mutating func setLoad(_ value: Double) {
        loadKg = Self.clampLoad(value)
    }

    public mutating func adjustLoad(steps: Int) {
        setLoad(loadKg + Double(steps) * Self.loadStepKg)
    }

    public mutating func setReps(_ value: Int) {
        reps = min(max(value, 1), Self.maxReps)
    }

    public mutating func setRIR(_ value: Int) {
        rir = min(max(value, 0), 10)
    }

    public mutating func setMindMuscleConnection(_ value: Int) {
        mindMuscleConnection = min(max(value, 1), 5)
    }

    public mutating func setPerceivedTension(_ value: Int) {
        perceivedTension = min(max(value, 1), 5)
    }

    public var input: WatchSetInput {
        WatchSetInput(
            exerciseName: exerciseName,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mindMuscleConnection,
            perceivedTension: perceivedTension,
            technique: technique
        )
    }

    private static func clampLoad(_ value: Double) -> Double {
        let snapped = (value / loadStepKg).rounded() * loadStepKg
        return min(max(snapped, 0), maxLoadKg)
    }
}
