public import Foundation
public import SpindleDomain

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
            let venueID = input.venueID ?? state.gyms.defaultVenueID
            let newSet = try ExerciseSetLog(
                exerciseName: trimmed,
                exerciseID: input.exerciseID ?? matched?.id,
                machineID: input.machineID,
                venueID: venueID,
                loadKg: input.loadKg,
                reps: input.reps,
                rir: input.rir,
                mindMuscleConnection: input.mindMuscleConnection,
                perceivedTension: input.perceivedTension,
                muscleGroup: savedMuscle(of: trimmed, id: input.exerciseID) ?? matched?.primaryMuscle,
                isWarmup: input.isWarmup,
                note: input.note,
                trainingDetails: input.trainingDetails
            )
            let existing = state.history.last {
                $0.source == .manualEntry
                    && $0.venueID == venueID
                    && $0.isMinimumViableSession == input.isMinimumViableSession
                    && calendar.isDate($0.startedAt, inSameDayAs: date)
            }
            let updated: WorkoutSession = if let existing {
                replacingSets(in: existing, with: existing.sets + [newSet], bumpDuration: true)
            } else {
                WorkoutSession(
                    id: makeID(),
                    startedAt: date,
                    durationMinutes: 15,
                    sets: [newSet],
                    isMinimumViableSession: input.isMinimumViableSession,
                    isGymVisit: true,
                    venueID: venueID,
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
                note: input.note,
                trainingDetails: input.trainingDetails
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

    /// The muscle the user gave an exercise they added themselves.
    private func savedMuscle(of name: String, id: String?) -> MuscleGroup? {
        let wanted = id ?? TrainingExerciseIdentity.id(for: name)
        return state.gyms.exerciseLibrary
            .first { $0.id == wanted || $0.name.caseInsensitiveCompare(name) == .orderedSame }
            .flatMap { MuscleGroup(named: $0.primaryMuscle) }
    }

    func serializedDirectWrite<T>(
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

    func replacingSets(
        in session: WorkoutSession,
        with sets: [ExerciseSetLog],
        bumpDuration: Bool
    ) -> WorkoutSession {
        WorkoutSession(
            id: session.id,
            startedAt: session.startedAt,
            durationMinutes: bumpDuration && session.recordedEndAt == nil ? max(
                session.durationMinutes,
                sets.count * 3
            ) : session
                .durationMinutes,
            sets: sets,
            isMinimumViableSession: session.isMinimumViableSession,
            isGymVisit: session.isGymVisit,
            venueID: session.venueID,
            source: session.source,
            recordedEndAt: session.recordedEndAt,
            sessionRPE: session.sessionRPE,
            sessionNotes: session.sessionNotes
        )
    }

    func replaceInHistory(_ session: WorkoutSession) {
        if let index = state.history.firstIndex(where: { $0.id == session.id }) {
            state.history[index] = session
        } else {
            state.history.append(session)
        }
        state.history.sort(by: WorkoutSession.chronologicalOrder)
    }
}
