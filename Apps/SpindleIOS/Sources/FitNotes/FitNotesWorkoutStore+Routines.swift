import Foundation
import SpindleAnalytics
import SpindleDomain

extension FitNotesWorkoutStore {
    /// Puts an exercise on the selected day and fills in the usual reps and rest.
    func adding(_ selection: FitNotesExerciseSelection) -> FitNotesExerciseSelection {
        let style = trainingStyle
        let resolvedReps = selection.reps ?? style.repRangeMax
        let resolvedRest = selection.restSeconds ?? style.defaultRestSeconds
        queueExercise(
            WorkoutRoutineExercise(
                exerciseName: selection.name,
                exerciseID: selection.exerciseID,
                defaultSets: 3,
                defaultReps: resolvedReps,
                defaultLoadKg: selection.loadKg,
                restSeconds: resolvedRest
            ),
            on: selectedDate
        )
        return FitNotesExerciseSelection(
            name: selection.name,
            exerciseID: selection.exerciseID,
            loadKg: selection.loadKg,
            reps: resolvedReps,
            restSeconds: resolvedRest,
            gymID: selection.gymID,
            machineID: selection.machineID,
            category: selection.category
        )
    }

    func queueExercise(_ item: WorkoutRoutineExercise, on date: Date) {
        let key = dayKey(for: date)
        var current = queuedByDay[key] ?? []
        let targetKey = FitNotesDayGrouper.normalizedKey(name: item.exerciseName, id: item.exerciseID)
        let alreadyQueued = current.contains {
            FitNotesDayGrouper.normalizedKey(name: $0.exerciseName, id: $0.exerciseID) == targetKey
        }
        guard !alreadyQueued else { return }
        current.append(item)
        queuedByDay[key] = current
    }

    func startRoutine(
        _ routine: WorkoutRoutine,
        on date: Date,
        replaceExisting: Bool = false,
        isMinimumViableSession: Bool = false
    ) {
        let key = dayKey(for: date)
        if replaceExisting || isMinimumViableSession {
            queuedByDay[key] = routine.exercises
        } else {
            for item in routine.exercises {
                queueExercise(item, on: date)
            }
        }
        if isMinimumViableSession {
            mvsDays.insert(key)
        } else {
            mvsDays.remove(key)
        }
        statusNotice = "Loaded \(routine.name) (\(routine.exercises.count) exercises)"
    }

    func copyLastWorkout(to date: Date, from history: [WorkoutSession]) {
        let dayStart = calendar.startOfDay(for: date)
        guard let latest = history.last(where: {
            !$0.sets.isEmpty && $0.startedAt < dayStart
        }) else { return }
        let derived = WorkoutRoutine.from(session: latest, name: "Last Workout", updatedAt: date)
        for item in derived.exercises {
            queueExercise(item, on: date)
        }
        statusNotice = "Copied \(derived.exercises.count) exercises from last workout"
    }

    func saveDayAsRoutine(name: String, from history: [WorkoutSession]) async {
        let daySessions = ExerciseProgressAnalytics.sessions(
            on: selectedDate,
            in: history,
            calendar: calendar
        )
        let sets = daySessions.flatMap(\.sets)
        let queued = queuedByDay[dayKey(for: selectedDate)] ?? []
        let queuedKeys = Set(queued.map {
            FitNotesDayGrouper.normalizedKey(name: $0.exerciseName, id: $0.exerciseID)
        })
        let combined = WorkoutSession(startedAt: selectedDate, durationMinutes: 30, sets: sets)
        let now = Date()
        let derived = WorkoutRoutine.from(session: combined, name: name, updatedAt: now)
        let exercises = queued + derived.exercises.filter {
            !queuedKeys.contains(FitNotesDayGrouper.normalizedKey(name: $0.exerciseName, id: $0.exerciseID))
        }
        guard !exercises.isEmpty else { return }
        let routine = WorkoutRoutine(name: name, exercises: exercises, updatedAt: now)
        await saveRoutine(routine)
        statusNotice = "Saved routine \"\(routine.name)\""
    }

    func saveRoutine(_ routine: WorkoutRoutine) async {
        do {
            try await routineRepository.save(routine)
            routines = try await routineRepository.loadAll()
        } catch {
            statusNotice = "Could not save routine."
        }
    }

    @discardableResult
    func deleteRoutine(id: UUID) async -> Bool {
        do {
            try await routineRepository.delete(id: id)
            routines = try await routineRepository.loadAll()
            return true
        } catch {
            statusNotice = "Could not delete routine."
            return false
        }
    }
}
