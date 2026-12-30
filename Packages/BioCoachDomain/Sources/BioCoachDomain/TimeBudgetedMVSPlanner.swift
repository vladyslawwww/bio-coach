/// Calculates a time-budgeted Minimum Viable Session that maximizes working stimulus inside the time
/// a user actually has in the gym instead of forcing a fixed 15-minute cap.
public enum TimeBudgetedMVSPlanner {
    static let setExecutionSeconds = 45
    static let transitionSeconds = 75
    private static let baselineRestSeconds = 60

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
        let counts = allocateMonotonicPrefix(
            prioritized: prioritized,
            workingBudgetSeconds: workingBudgetSeconds
        )
        let restCap = expandRestCap(
            prioritized: prioritized,
            counts: counts,
            workingBudgetSeconds: workingBudgetSeconds,
            maxRest: min(120, 45 + budgetMinutes)
        )
        let ordered = buildOrderedExercises(prioritized: prioritized, counts: counts, restCap: restCap)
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
        let summary = "\(estimatedMin)m · \(ordered.count) exercises · \(totalSets) sets · \(restCap)s rest"
        return TimeBudgetedMVSPlan(
            availableMinutes: budgetMinutes,
            estimatedMinutes: estimatedMin,
            routine: fitted,
            recommendedRestSeconds: restCap,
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

    /// Generates a budget-independent set-addition order so prefix selection is strictly monotonic.
    private static func setAdditionOrder(for prioritized: [IndexedExercise]) -> [Int] {
        var order: [Int] = []
        var scheduled = Array(repeating: 0, count: prioritized.count)
        for idx in prioritized.indices {
            let seed = min(prioritized[idx].item.defaultSets, 2)
            for _ in 0 ..< seed {
                order.append(idx)
                scheduled[idx] += 1
            }
        }
        var added = true
        while added {
            added = false
            for idx in prioritized.indices where scheduled[idx] < prioritized[idx].item.defaultSets {
                order.append(idx)
                scheduled[idx] += 1
                added = true
            }
        }
        return order
    }

    private static func allocateMonotonicPrefix(
        prioritized: [IndexedExercise],
        workingBudgetSeconds: Int
    ) -> [Int] {
        let steps = setAdditionOrder(for: prioritized)
        var counts = Array(repeating: 0, count: prioritized.count)
        var usedSeconds = 0
        for (stepIdx, exIdx) in steps.enumerated() {
            let item = prioritized[exIdx].item
            let rest = min(item.restSeconds, baselineRestSeconds)
            let cost = counts[exIdx] == 0
                ? transitionSeconds + setExecutionSeconds
                : setExecutionSeconds + rest
            guard stepIdx == 0 || usedSeconds + cost <= workingBudgetSeconds else { break }
            counts[exIdx] += 1
            usedSeconds += cost
        }
        return counts
    }

    private static func expandRestCap(
        prioritized: [IndexedExercise],
        counts: [Int],
        workingBudgetSeconds: Int,
        maxRest: Int
    ) -> Int {
        guard maxRest > baselineRestSeconds else { return baselineRestSeconds }
        var best = baselineRestSeconds
        for candidate in stride(from: baselineRestSeconds + 5, through: maxRest, by: 5) {
            let cost = totalWorkingSeconds(prioritized: prioritized, counts: counts, restCap: candidate)
            if cost <= workingBudgetSeconds {
                best = candidate
            } else {
                break
            }
        }
        return best
    }

    private static func totalWorkingSeconds(
        prioritized: [IndexedExercise],
        counts: [Int],
        restCap: Int
    ) -> Int {
        zip(prioritized, counts).reduce(0) { total, pair in
            guard pair.1 > 0 else { return total }
            let rest = min(pair.0.item.restSeconds, restCap)
            let work = pair.1 * setExecutionSeconds + max(0, pair.1 - 1) * rest
            return total + transitionSeconds + work
        }
    }

    private static func buildOrderedExercises(
        prioritized: [IndexedExercise],
        counts: [Int],
        restCap: Int
    ) -> [WorkoutRoutineExercise] {
        prioritized.indices.compactMap { idx -> IndexedExercise? in
            guard counts[idx] > 0 else { return nil }
            let entry = prioritized[idx]
            return IndexedExercise(
                offset: entry.offset,
                item: fittedExercise(entry.item, sets: counts[idx], restCap: restCap)
            )
        }
        .sorted { $0.offset < $1.offset }
        .map(\.item)
    }
}
