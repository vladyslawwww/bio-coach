/// Deterministic workout plan squeezed to maximize stimulus inside a user-supplied gym time budget.
public struct TimeBudgetedMVSPlan: Equatable, Sendable {
    public let availableMinutes: Int
    public let estimatedMinutes: Int
    public let routine: WorkoutRoutine
    public let recommendedRestSeconds: Int
    public let totalWorkingSets: Int
    public let strategySummary: String

    public init(
        availableMinutes: Int,
        estimatedMinutes: Int,
        routine: WorkoutRoutine,
        recommendedRestSeconds: Int,
        totalWorkingSets: Int,
        strategySummary: String
    ) {
        self.availableMinutes = availableMinutes
        self.estimatedMinutes = estimatedMinutes
        self.routine = routine
        self.recommendedRestSeconds = recommendedRestSeconds
        self.totalWorkingSets = totalWorkingSets
        self.strategySummary = strategySummary
    }
}

extension TimeBudgetedMVSPlanner {
    static func fittedExercise(
        _ item: WorkoutRoutineExercise,
        sets: Int,
        restCap: Int
    ) -> WorkoutRoutineExercise {
        WorkoutRoutineExercise(
            id: item.id,
            exerciseName: item.exerciseName,
            exerciseID: item.exerciseID,
            muscleGroup: item.muscleGroup,
            defaultSets: sets,
            defaultReps: item.defaultReps,
            defaultLoadKg: item.defaultLoadKg,
            restSeconds: min(item.restSeconds, restCap),
            maximumReps: item.maximumReps,
            targetRIR: item.targetRIR,
            coachingCue: item.coachingCue,
            demoImage: item.demoImage,
            demoSource: item.demoSource,
            demoVideo: item.demoVideo
        )
    }

    static func estimateWorkingSeconds(_ exercises: [WorkoutRoutineExercise]) -> Int {
        exercises.reduce(0) { total, item in
            let work = item.defaultSets * setExecutionSeconds
                + max(0, item.defaultSets - 1) * item.restSeconds
            return total + transitionSeconds + work
        }
    }
}
