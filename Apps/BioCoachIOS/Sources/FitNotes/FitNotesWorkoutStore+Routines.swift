import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension FitNotesWorkoutStore {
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

    func startRoutine(_ routine: WorkoutRoutine, on date: Date) {
        for item in routine.exercises {
            queueExercise(item, on: date)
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
        let routine: WorkoutRoutine
        if !sets.isEmpty {
            let combined = WorkoutSession(startedAt: selectedDate, durationMinutes: 30, sets: sets)
            routine = WorkoutRoutine.from(session: combined, name: name, updatedAt: Date())
        } else {
            let queued = queuedByDay[dayKey(for: selectedDate)] ?? []
            guard !queued.isEmpty else { return }
            routine = WorkoutRoutine(name: name, exercises: queued, updatedAt: Date())
        }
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

    func adjustRestTimer(by delta: TimeInterval) {
        let now = Date()
        let remaining = restTimer?.remaining(at: now) ?? 0
        restTimer = .started(duration: max(5, remaining + delta), at: now)
    }

    func skipRestTimer() {
        restTimer = nil
    }
}
