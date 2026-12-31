import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension FitNotesWorkoutStore {
    func logSet(
        _ input: DirectSetInput,
        restSeconds: Int,
        into trainingStore: TrainingSessionStore,
        onWorkoutSaved: @escaping () -> Void
    ) async {
        do {
            let effectiveInput = DirectSetInput(
                exerciseName: input.exerciseName,
                exerciseID: input.exerciseID,
                loadKg: input.loadKg,
                reps: input.reps,
                rir: input.rir,
                mindMuscleConnection: input.mindMuscleConnection,
                perceivedTension: input.perceivedTension,
                isWarmup: input.isWarmup,
                note: input.note,
                isMinimumViableSession: input.isMinimumViableSession
                    || mvsDays.contains(dayKey(for: selectedDate)),
                machineID: input.machineID,
                venueID: input.venueID,
                trainingDetails: input.trainingDetails
            )
            let result = try await trainingStore.coordinator.logDirectSet(
                effectiveInput,
                on: selectedDate,
                calendar: calendar
            )
            if !input.isWarmup {
                restTimer = .started(duration: TimeInterval(restSeconds), at: Date())
            }
            let priorSameSession = result.session.sets.filter { $0.id != result.set.id }
            let badges = ExerciseProgressAnalytics.prBadges(
                for: result.set,
                in: trainingStore.state.history,
                excludingSessionID: result.session.id,
                priorTo: result.session.startedAt,
                priorSameSessionSets: priorSameSession
            )
            statusNotice = badges.isEmpty ? nil : "New \(badges[0].shortLabel) on \(input.exerciseName)!"
            onWorkoutSaved()
        } catch {
            statusNotice = "Could not save set."
        }
    }

    func updateSet(
        entry: FitNotesLoggedEntry,
        input: DirectSetInput,
        in trainingStore: TrainingSessionStore,
        onWorkoutSaved: @escaping () -> Void
    ) async {
        do {
            _ = try await trainingStore.coordinator.updateDirectSet(
                sessionID: entry.sessionID,
                setID: entry.loggedSet.id,
                input: input
            )
            onWorkoutSaved()
        } catch {
            statusNotice = "Could not update set."
        }
    }

    func deleteSet(
        entry: FitNotesLoggedEntry,
        in trainingStore: TrainingSessionStore,
        onWorkoutSaved: @escaping () -> Void
    ) async {
        do {
            try await trainingStore.coordinator.deleteDirectSet(
                sessionID: entry.sessionID,
                setID: entry.loggedSet.id
            )
            onWorkoutSaved()
        } catch {
            statusNotice = "Could not delete set."
        }
    }
}
