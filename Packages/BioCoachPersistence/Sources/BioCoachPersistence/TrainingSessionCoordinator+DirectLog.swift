public import BioCoachDomain
public import Foundation

public extension TrainingSessionCoordinator {
    /// Atomically appends a FitNotes-style set to the given day's workout session (creating one if needed).
    @discardableResult
    func logDirectSet(
        _ input: DirectSetInput,
        on date: Date,
        calendar: Calendar = .current
    ) async throws -> (session: WorkoutSession, set: ExerciseSetLog) {
        try await serializedDirectWrite {
            try validateDirectInput(input)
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
    }

    /// Atomically updates an existing logged set in a saved session.
    @discardableResult
    func updateDirectSet(
        sessionID: UUID,
        setID: UUID,
        input: DirectSetInput
    ) async throws -> WorkoutSession? {
        try await serializedDirectWrite {
            try validateDirectInput(input)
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
    }

    /// Atomically deletes a single logged set; deletes the parent session if it has no remaining sets.
    func deleteDirectSet(sessionID: UUID, setID: UUID) async throws {
        try await serializedDirectWrite {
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
    }

    /// Restores a previously deleted set (used by Coach Undo) into its original session or recreates it.
    func restoreDirectSet(
        _ set: ExerciseSetLog,
        intoSessionID sessionID: UUID,
        startedAt: Date
    ) async throws {
        try await serializedDirectWrite {
            let updated: WorkoutSession = if
                let existing = state.history
                    .first(where: { $0.id == sessionID })
            {
                if existing.sets.contains(where: { $0.id == set.id }) {
                    existing
                } else {
                    replacingSets(in: existing, with: existing.sets + [set], bumpDuration: false)
                }
            } else {
                WorkoutSession(
                    id: sessionID,
                    startedAt: startedAt,
                    durationMinutes: 15,
                    sets: [set],
                    isMinimumViableSession: false,
                    isGymVisit: true,
                    venueID: state.venuePreferences.defaultVenueID,
                    source: .manualEntry
                )
            }
            try await repository.upsert(updated)
            replaceInHistory(updated)
        }
    }

    private func validateDirectInput(_ input: DirectSetInput) throws {
        guard input.loadKg.isFinite, input.loadKg <= ExerciseSetLog.maxLoadKg else {
            throw DomainValidationError.outOfRange(
                field: "loadKg",
                value: Int(ExerciseSetLog.maxLoadKg) + 1,
                min: 0,
                max: Int(ExerciseSetLog.maxLoadKg)
            )
        }
        guard input.reps <= ExerciseSetLog.maxReps else {
            throw DomainValidationError.outOfRange(
                field: "reps",
                value: input.reps,
                min: 1,
                max: ExerciseSetLog.maxReps
            )
        }
    }

    private func serializedDirectWrite<T>(
        _ operation: @MainActor () async throws -> T
    ) async throws -> T {
        if directWriteActive {
            await withCheckedContinuation { continuation in
                directWriteWaiters.append(continuation)
            }
        }
        directWriteActive = true
        defer {
            if directWriteWaiters.isEmpty {
                directWriteActive = false
            } else {
                directWriteWaiters.removeFirst().resume()
            }
        }
        return try await operation()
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
