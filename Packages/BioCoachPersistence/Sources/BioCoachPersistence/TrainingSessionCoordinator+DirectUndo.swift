public import BioCoachDomain
public import Foundation

public extension TrainingSessionCoordinator {
    /// Replaces an existing set verbatim so cleared notes and original fields restore exactly.
    @discardableResult
    func replaceDirectSet(
        _ exactSet: ExerciseSetLog,
        inSessionID sessionID: UUID
    ) async throws -> WorkoutSession? {
        try await serializedDirectWrite {
            guard
                let session = state.history.first(where: { $0.id == sessionID }),
                let index = session.sets.firstIndex(where: { $0.id == exactSet.id })
            else { return nil }
            var sets = session.sets
            sets[index] = exactSet
            let updated = replacingSets(in: session, with: sets, bumpDuration: false)
            try await repository.upsert(updated)
            replaceInHistory(updated)
            return updated
        }
    }

    /// Restores a deleted set at its original position while preserving parent session metadata.
    func restoreDirectSet(
        _ set: ExerciseSetLog,
        templateSession: WorkoutSession,
        atIndex: Int? = nil
    ) async throws {
        try await serializedDirectWrite {
            let updated: WorkoutSession
            if let existing = state.history.first(where: { $0.id == templateSession.id }) {
                if existing.sets.contains(where: { $0.id == set.id }) {
                    updated = existing
                } else {
                    var sets = existing.sets
                    let insertionIndex = min(max(0, atIndex ?? sets.count), sets.count)
                    sets.insert(set, at: insertionIndex)
                    updated = replacingSets(in: existing, with: sets, bumpDuration: false)
                }
            } else {
                updated = replacingSets(in: templateSession, with: [set], bumpDuration: false)
            }
            try await repository.upsert(updated)
            replaceInHistory(updated)
        }
    }

    func validateDirectInput(_ input: DirectSetInput) throws {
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
}
