public import BioCoachDomain
public import Foundation

/// Structured input for direct FitNotes-style set logging and AI harness set mutations.
public struct DirectSetInput: Equatable, Sendable {
    public let exerciseName: String
    public let exerciseID: String?
    public let loadKg: Double
    public let reps: Int
    public let rir: Int
    public let mindMuscleConnection: Int
    public let perceivedTension: Int
    public let isWarmup: Bool
    public let note: String?

    public init(
        exerciseName: String,
        exerciseID: String? = nil,
        loadKg: Double,
        reps: Int,
        rir: Int = 2,
        mindMuscleConnection: Int = 4,
        perceivedTension: Int = 4,
        isWarmup: Bool = false,
        note: String? = nil
    ) {
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.isWarmup = isWarmup
        self.note = note
    }
}

public extension TrainingSessionCoordinator {
    /// Atomically appends a FitNotes-style set to the given day's workout session (creating one if needed).
    @discardableResult
    func logDirectSet(
        _ input: DirectSetInput,
        on date: Date,
        calendar: Calendar = .current
    ) async throws -> (session: WorkoutSession, set: ExerciseSetLog) {
        let trimmed = input.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = ExerciseCatalog.match(name: trimmed)
        let newSet = try ExerciseSetLog(
            exerciseName: trimmed,
            exerciseID: input.exerciseID ?? matched?.id,
            loadKg: input.loadKg,
            reps: input.reps,
            rir: input.rir,
            mindMuscleConnection: input.mindMuscleConnection,
            perceivedTension: input.perceivedTension,
            muscleGroup: matched?.primaryMuscle,
            isWarmup: input.isWarmup,
            note: input.note
        )
        let existing = state.history.last {
            $0.source == .manualEntry && calendar.isDate($0.startedAt, inSameDayAs: date)
        }
        let updated: WorkoutSession = if let existing {
            replacingSets(in: existing, with: existing.sets + [newSet], bumpDuration: true)
        } else {
            WorkoutSession(
                id: makeID(),
                startedAt: date,
                durationMinutes: 15,
                sets: [newSet],
                isMinimumViableSession: false,
                isGymVisit: true,
                venueID: state.venuePreferences.defaultVenueID,
                source: .manualEntry
            )
        }
        try await repository.upsert(updated)
        replaceInHistory(updated)
        return (updated, newSet)
    }

    /// Atomically updates an existing logged set in a saved session.
    @discardableResult
    func updateDirectSet(
        sessionID: UUID,
        setID: UUID,
        input: DirectSetInput
    ) async throws -> WorkoutSession? {
        guard
            let session = state.history.first(where: { $0.id == sessionID }),
            let index = session.sets.firstIndex(where: { $0.id == setID })
        else { return nil }
        let original = session.sets[index]
        let revised = try original.revising(
            exerciseName: original.exerciseName,
            loadKg: input.loadKg,
            reps: input.reps,
            rir: input.rir,
            ratings: (original.mindMuscleConnection, original.perceivedTension),
            isWarmup: input.isWarmup,
            note: input.note
        )
        var sets = session.sets
        sets[index] = revised
        let updated = replacingSets(in: session, with: sets, bumpDuration: false)
        try await repository.upsert(updated)
        replaceInHistory(updated)
        return updated
    }

    /// Atomically deletes a single logged set; deletes the parent session if it has no remaining sets.
    func deleteDirectSet(sessionID: UUID, setID: UUID) async throws {
        guard let session = state.history.first(where: { $0.id == sessionID }) else { return }
        let remaining = session.sets.filter { $0.id != setID }
        guard remaining.count != session.sets.count else { return }
        if remaining.isEmpty {
            try await repository.delete(id: session.id)
            state.history.removeAll { $0.id == session.id }
            return
        }
        let updated = replacingSets(in: session, with: remaining, bumpDuration: false)
        try await repository.upsert(updated)
        replaceInHistory(updated)
    }

    private func replacingSets(
        in session: WorkoutSession,
        with sets: [ExerciseSetLog],
        bumpDuration: Bool
    ) -> WorkoutSession {
        WorkoutSession(
            id: session.id,
            startedAt: session.startedAt,
            durationMinutes: bumpDuration ? max(session.durationMinutes, sets.count * 3) : session
                .durationMinutes,
            sets: sets,
            isMinimumViableSession: session.isMinimumViableSession,
            isGymVisit: session.isGymVisit,
            venueID: session.venueID,
            confirmedEligibleMembershipIDs: session.confirmedEligibleMembershipIDs,
            isShortened: session.isShortened,
            source: session.source
        )
    }

    private func replaceInHistory(_ session: WorkoutSession) {
        if let index = state.history.firstIndex(where: { $0.id == session.id }) {
            state.history[index] = session
        } else {
            state.history.append(session)
        }
        state.history.sort(by: WorkoutSession.chronologicalOrder)
    }
}
