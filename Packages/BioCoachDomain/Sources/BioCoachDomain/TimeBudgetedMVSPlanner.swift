/// Calculates a time-budgeted Minimum Viable Session that maximizes working stimulus inside the time
/// a user actually has in the gym instead of forcing a fixed 15-minute cap.
public enum TimeBudgetedMVSPlanner {
    static let setExecutionSeconds = 45
    static let transitionSeconds = 75

    private struct IndexedExercise {
        let offset: Int
        let item: WorkoutRoutineExercise
    }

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

        let warmupSeconds = min(300, 150 + (budgetMinutes - 10) * 3)
        let workingBudgetSeconds = max(300, budgetMinutes * 60 - warmupSeconds)
        let prioritized = prioritizeExercises(routine.exercises)
        let baseRest = min(120, 45 + budgetMinutes)
        let allocated = allocateRoutine(
            prioritized: prioritized,
            workingBudgetSeconds: workingBudgetSeconds,
            restSeconds: baseRest
        )
        let ordered = allocated.sorted { $0.offset < $1.offset }.map(\.item)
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

    private static func prioritizeExercises(
        _ exercises: [WorkoutRoutineExercise]
    ) -> [IndexedExercise] {
        exercises.enumerated().map { IndexedExercise(offset: $0.offset, item: $0.element) }
            .sorted { lhs, rhs in
                let leftSFR = exerciseScore(lhs.item, index: lhs.offset)
                let rightSFR = exerciseScore(rhs.item, index: rhs.offset)
                return leftSFR == rightSFR ? lhs.offset < rhs.offset : leftSFR > rightSFR
            }
    }

    private static func exerciseScore(_ item: WorkoutRoutineExercise, index: Int) -> Int {
        let catalog = item.exerciseID.flatMap(ExerciseCatalog.find(id:))
            ?? ExerciseCatalog.match(name: item.exerciseName)
        let sfr = catalog?.stimulusToFatigueRatio ?? 3
        let earlyCompoundBonus = index < 2 ? 2 : 0
        return sfr * 2 + earlyCompoundBonus
    }

    private static func allocateRoutine(
        prioritized: [IndexedExercise],
        workingBudgetSeconds: Int,
        restSeconds: Int
    ) -> [IndexedExercise] {
        let startSets = workingBudgetSeconds < 720 ? 1 : 2
        var counts = Array(repeating: 0, count: prioritized.count)
        var usedSeconds = 0

        for idx in prioritized.indices {
            let item = prioritized[idx].item
            let seedSets = min(item.defaultSets, startSets)
            let cost = exerciseCost(sets: seedSets, item: item, restCap: restSeconds)
            if idx == 0 || usedSeconds + cost <= workingBudgetSeconds {
                counts[idx] = seedSets
                usedSeconds += cost
            }
        }
        expandSets(
            prioritized: prioritized,
            counts: &counts,
            usedSeconds: &usedSeconds,
            budget: workingBudgetSeconds,
            restCap: restSeconds
        )
        return prioritized.indices.compactMap { idx -> IndexedExercise? in
            guard counts[idx] > 0 else { return nil }
            let entry = prioritized[idx]
            return IndexedExercise(
                offset: entry.offset,
                item: fittedExercise(entry.item, sets: counts[idx], restCap: restSeconds)
            )
        }
    }

    private static func expandSets(
        prioritized: [IndexedExercise],
        counts: inout [Int],
        usedSeconds: inout Int,
        budget: Int,
        restCap: Int
    ) {
        var expanded = true
        while expanded {
            expanded = false
            for idx in prioritized.indices where counts[idx] > 0 {
                let item = prioritized[idx].item
                let addCost = setExecutionSeconds + min(item.restSeconds, restCap)
                if counts[idx] < item.defaultSets, usedSeconds + addCost <= budget {
                    counts[idx] += 1
                    usedSeconds += addCost
                    expanded = true
                }
            }
            if !expanded {
                expanded = admitUnselectedExercise(
                    prioritized: prioritized,
                    counts: &counts,
                    usedSeconds: &usedSeconds,
                    budget: budget,
                    restCap: restCap
                )
            }
        }
    }

    private static func admitUnselectedExercise(
        prioritized: [IndexedExercise],
        counts: inout [Int],
        usedSeconds: inout Int,
        budget: Int,
        restCap: Int
    ) -> Bool {
        for idx in prioritized.indices where counts[idx] == 0 {
            let firstSetCost = exerciseCost(sets: 1, item: prioritized[idx].item, restCap: restCap)
            if usedSeconds + firstSetCost <= budget {
                counts[idx] = 1
                usedSeconds += firstSetCost
                return true
            }
        }
        return false
    }

    private static func exerciseCost(sets: Int, item: WorkoutRoutineExercise, restCap: Int) -> Int {
        let rest = min(item.restSeconds, restCap)
        return transitionSeconds + sets * setExecutionSeconds + max(0, sets - 1) * rest
    }
}
