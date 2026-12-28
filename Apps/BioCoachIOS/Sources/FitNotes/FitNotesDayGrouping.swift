import BioCoachAnalytics
import BioCoachDomain
import Foundation

struct FitNotesLoggedEntry: Identifiable, Equatable {
    let sessionID: UUID
    let loggedSet: ExerciseSetLog
    let prBadges: [ExercisePRKind]
    var id: UUID {
        loggedSet.id
    }
}

struct FitNotesExerciseGroup: Identifiable, Equatable {
    let id: String
    let exerciseName: String
    let exerciseID: String?
    let muscleGroup: MuscleGroup?
    let entries: [FitNotesLoggedEntry]
    let target: WorkoutRoutineExercise?

    var targetSets: Int? {
        target?.defaultSets
    }

    var defaultReps: Int? {
        target?.defaultReps
    }

    var defaultLoadKg: Double? {
        target?.defaultLoadKg
    }

    let restSeconds: Int

    var workingSetCount: Int {
        entries.filter { !$0.loggedSet.isWarmup }.count
    }

    var totalVolumeKg: Double {
        entries.filter { !$0.loggedSet.isWarmup }.reduce(0) { $0 + $1.loggedSet.setVolumeKg }
    }
}

private struct FitNotesExerciseMeta {
    let name: String
    let id: String?
    let muscle: MuscleGroup?
}

private struct FitNotesDayAccumulator {
    var order: [String] = []
    var entriesByKey: [String: [FitNotesLoggedEntry]] = [:]
    var metaByKey: [String: FitNotesExerciseMeta] = [:]
    var queuedByKey: [String: WorkoutRoutineExercise] = [:]
}

enum FitNotesDayGrouper {
    static func normalizedKey(name: String, id: String?) -> String {
        if let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return id.lowercased()
        }
        if let matched = ExerciseCatalog.match(name: name) {
            return matched.id.lowercased()
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func buildGroups(
        for date: Date,
        history: [WorkoutSession],
        queued: [WorkoutRoutineExercise],
        defaultRestSeconds: Int,
        calendar: Calendar
    ) -> [FitNotesExerciseGroup] {
        var acc = FitNotesDayAccumulator()
        collectLogged(on: date, history: history, calendar: calendar, into: &acc)
        collectQueued(queued, into: &acc)
        return acc.order.compactMap { key in
            guard let meta = acc.metaByKey[key] else { return nil }
            let queuedItem = acc.queuedByKey[key]
            return FitNotesExerciseGroup(
                id: key,
                exerciseName: meta.name,
                exerciseID: meta.id,
                muscleGroup: meta.muscle,
                entries: acc.entriesByKey[key] ?? [],
                target: queuedItem,
                restSeconds: queuedItem?.restSeconds ?? defaultRestSeconds
            )
        }
    }

    private static func collectLogged(
        on date: Date,
        history: [WorkoutSession],
        calendar: Calendar,
        into acc: inout FitNotesDayAccumulator
    ) {
        for session in ExerciseProgressAnalytics.sessions(on: date, in: history, calendar: calendar) {
            var seenInSession: [ExerciseSetLog] = []
            for set in session.sets {
                let key = normalizedKey(name: set.exerciseName, id: set.exerciseID)
                if acc.entriesByKey[key] == nil {
                    acc.order.append(key)
                    acc.metaByKey[key] = FitNotesExerciseMeta(
                        name: set.exerciseName,
                        id: set.exerciseID,
                        muscle: set.muscleGroup ?? ExerciseCatalog.match(name: set.exerciseName)?
                            .primaryMuscle
                    )
                }
                let badges = ExerciseProgressAnalytics.prBadges(
                    for: set,
                    in: history,
                    excludingSessionID: session.id,
                    priorTo: session.startedAt,
                    priorSameSessionSets: seenInSession
                )
                seenInSession.append(set)
                acc.entriesByKey[key, default: []].append(
                    FitNotesLoggedEntry(sessionID: session.id, loggedSet: set, prBadges: badges)
                )
            }
        }
    }

    private static func collectQueued(
        _ queued: [WorkoutRoutineExercise],
        into acc: inout FitNotesDayAccumulator
    ) {
        for item in queued {
            let key = normalizedKey(name: item.exerciseName, id: item.exerciseID)
            acc.queuedByKey[key] = item
            if acc.metaByKey[key] == nil {
                acc.order.append(key)
                acc.metaByKey[key] = FitNotesExerciseMeta(
                    name: item.exerciseName,
                    id: item.exerciseID,
                    muscle: item.muscleGroup
                )
            }
        }
    }
}
