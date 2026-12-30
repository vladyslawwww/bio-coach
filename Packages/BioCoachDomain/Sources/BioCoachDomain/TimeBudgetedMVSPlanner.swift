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

/// Calculates a time-budgeted Minimum Viable Session that maximizes working stimulus inside the time
/// a user actually has in the gym instead of forcing a fixed 15-minute cap.
public enum TimeBudgetedMVSPlanner {
    private static let setExecutionSeconds = 45
    private static let transitionSeconds = 75

    public static func plan(
        from routine: WorkoutRoutine,
        availableMinutes: Int
    ) -> TimeBudgetedMVSPlan {
        let budgetMinutes = min(max(availableMinutes, 10), 120)
        guard !routine.exercises.isEmpty else {
            return TimeBudgetedMVSPlan(
                availableMinutes: budgetMinutes,
                estimatedMinutes: 0,
                routine: routine,
                recommendedRestSeconds: 90,
                totalWorkingSets: 0,
                strategySummary: "\(budgetMinutes) min budget · add exercises first"
            )
        }

        let warmupSeconds = warmupDurationSeconds(for: budgetMinutes)
        let workingBudgetSeconds = max(300, budgetMinutes * 60 - warmupSeconds)
        let prioritized = prioritizeExercises(routine.exercises)
        let baseRest = recommendedRestSeconds(for: budgetMinutes)
        let selected = selectExercises(
            prioritized: prioritized,
            workingBudgetSeconds: workingBudgetSeconds,
            restSeconds: baseRest
        )
        let allocated = allocateSets(
            selected: selected,
            workingBudgetSeconds: workingBudgetSeconds,
            restSeconds: baseRest
        )
        let ordered = restoreOriginalOrder(allocated, original: routine.exercises)
        let totalSets = ordered.reduce(0) { $0 + $1.defaultSets }
        let estimatedSec = warmupSeconds + estimateWorkingSeconds(ordered)
        let estimatedMin = max(1, Int((Double(estimatedSec) / 60.0).rounded()))
        let fitted = WorkoutRoutine(
            id: routine.id,
            name: "\(routine.name) (\(budgetMinutes)m MVS)",
            exercises: ordered,
            notes: routine.notes,
            updatedAt: routine.updatedAt
        )
        let summary = "\(estimatedMin)m · \(ordered.count) exercises · \(totalSets) sets · \(baseRest)s rest"
        return TimeBudgetedMVSPlan(
            availableMinutes: budgetMinutes,
            estimatedMinutes: estimatedMin,
            routine: fitted,
            recommendedRestSeconds: baseRest,
            totalWorkingSets: totalSets,
            strategySummary: summary
        )
    }

    private static func warmupDurationSeconds(for minutes: Int) -> Int {
        if minutes <= 20 {
            return 180
        }
        if minutes <= 35 {
            return 240
        }
        return 300
    }

    private static func recommendedRestSeconds(for minutes: Int) -> Int {
        if minutes <= 20 {
            return 60
        }
        if minutes <= 35 {
            return 75
        }
        if minutes <= 50 {
            return 90
        }
        return 120
    }

    private static func prioritizeExercises(
        _ exercises: [WorkoutRoutineExercise]
    ) -> [WorkoutRoutineExercise] {
        exercises.enumerated().sorted { lhs, rhs in
            let leftSFR = exerciseScore(lhs.element, index: lhs.offset)
            let rightSFR = exerciseScore(rhs.element, index: rhs.offset)
            return leftSFR == rightSFR ? lhs.offset < rhs.offset : leftSFR > rightSFR
        }.map(\.element)
    }

    private static func exerciseScore(_ item: WorkoutRoutineExercise, index: Int) -> Int {
        let catalog = item.exerciseID.flatMap(ExerciseCatalog.find(id:))
            ?? ExerciseCatalog.match(name: item.exerciseName)
        let sfr = catalog?.stimulusToFatigueRatio ?? 3
        let earlyCompoundBonus = index < 2 ? 2 : 0
        return sfr * 2 + earlyCompoundBonus
    }

    private static func selectExercises(
        prioritized: [WorkoutRoutineExercise],
        workingBudgetSeconds: Int,
        restSeconds: Int
    ) -> [WorkoutRoutineExercise] {
        let minSetsPerExercise = workingBudgetSeconds < 720 ? 1 : 2
        let costPerExercise = transitionSeconds
            + minSetsPerExercise * setExecutionSeconds
            + max(0, minSetsPerExercise - 1) * restSeconds
        let maxCount = max(1, workingBudgetSeconds / max(1, costPerExercise))
        return Array(prioritized.prefix(min(prioritized.count, maxCount)))
    }

    private static func allocateSets(
        selected: [WorkoutRoutineExercise],
        workingBudgetSeconds: Int,
        restSeconds: Int
    ) -> [WorkoutRoutineExercise] {
        let startSets = workingBudgetSeconds < 720 ? 1 : 2
        var counts = selected.map { min($0.defaultSets, startSets) }
        var usedSeconds = estimateSeconds(counts: counts, selected: selected, restSeconds: restSeconds)
        let perSetCost = setExecutionSeconds + restSeconds

        var expanded = true
        while expanded {
            expanded = false
            for idx in selected.indices where counts[idx] < selected[idx].defaultSets {
                guard usedSeconds + perSetCost <= workingBudgetSeconds else { continue }
                counts[idx] += 1
                usedSeconds += perSetCost
                expanded = true
            }
        }
        return zip(selected, counts).map { item, sets in
            WorkoutRoutineExercise(
                id: item.id,
                exerciseName: item.exerciseName,
                exerciseID: item.exerciseID,
                muscleGroup: item.muscleGroup,
                defaultSets: sets,
                defaultReps: item.defaultReps,
                defaultLoadKg: item.defaultLoadKg,
                restSeconds: min(item.restSeconds, restSeconds),
                maximumReps: item.maximumReps,
                targetRIR: item.targetRIR,
                coachingCue: item.coachingCue,
                demoImage: item.demoImage,
                demoSource: item.demoSource,
                demoVideo: item.demoVideo
            )
        }
    }

    private static func restoreOriginalOrder(
        _ allocated: [WorkoutRoutineExercise],
        original: [WorkoutRoutineExercise]
    ) -> [WorkoutRoutineExercise] {
        let byID = Dictionary(uniqueKeysWithValues: allocated.map { ($0.id, $0) })
        return original.compactMap { byID[$0.id] }
    }

    private static func estimateSeconds(
        counts: [Int],
        selected: [WorkoutRoutineExercise],
        restSeconds: Int
    ) -> Int {
        zip(counts, selected).reduce(0) { total, pair in
            let rest = min(pair.1.restSeconds, restSeconds)
            let work = pair.0 * setExecutionSeconds + max(0, pair.0 - 1) * rest
            return total + transitionSeconds + work
        }
    }

    private static func estimateWorkingSeconds(_ exercises: [WorkoutRoutineExercise]) -> Int {
        exercises.reduce(0) { total, item in
            let work = item.defaultSets * setExecutionSeconds
                + max(0, item.defaultSets - 1) * item.restSeconds
            return total + transitionSeconds + work
        }
    }
}
