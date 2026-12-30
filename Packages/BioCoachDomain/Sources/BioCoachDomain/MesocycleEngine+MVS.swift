import Foundation

public extension MesocycleEngine {
    /// Compresses a planned day into a 15-minute ADHD MVS while prioritizing muscles below weekly MV.
    static func compressForMVS(
        day: MesocycleDay,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = [],
        maxExercises: Int = defaultMVSMaxExercises
    ) -> MesocycleDay {
        let limit = max(1, maxExercises)
        let ordered = prioritizedSlots(
            for: day,
            weeklyCompletedSets: weeklyCompletedSets,
            remainingDays: remainingDays
        )
        let compressed = ordered.prefix(limit).map { slot in
            cappedSlot(slot, maxSets: defaultMVSSetsPerExercise)
        }
        return MesocycleDay(
            id: day.id,
            dayIndex: day.dayIndex,
            title: "\(day.title) (15-min MVS)",
            slots: compressed
        )
    }

    /// Compresses a planned mesocycle day to fit a user-provided gym time budget (`availableMinutes`).
    static func compressForTimeBudget(
        day: MesocycleDay,
        availableMinutes: Int,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = []
    ) -> MesocycleDay {
        let budget = min(max(availableMinutes, 10), 120)
        let maxExercises = max(1, min(day.slots.count, budget / 8))
        let targetSetsCap = budget >= 40 ? 4 : (budget >= 25 ? 3 : 2)
        let ordered = prioritizedSlots(
            for: day,
            weeklyCompletedSets: weeklyCompletedSets,
            remainingDays: remainingDays
        )
        let adjusted = ordered.prefix(maxExercises).map { slot in
            cappedSlot(slot, maxSets: targetSetsCap)
        }
        return MesocycleDay(
            id: day.id,
            dayIndex: day.dayIndex,
            title: "\(day.title) (\(budget)-min MVS)",
            slots: adjusted
        )
    }

    private static func prioritizedSlots(
        for day: MesocycleDay,
        weeklyCompletedSets: [MuscleGroup: Double],
        remainingDays: [MesocycleDay]
    ) -> [PlannedExerciseSlot] {
        let hasWeeklyContext = !remainingDays.isEmpty || !weeklyCompletedSets.isEmpty
        let futureSupply = countFutureSlots(in: remainingDays, excludingDayID: day.id)
        return day.slots.enumerated().sorted { lhs, rhs in
            let leftKey = mvsKey(
                lhs.element,
                completed: weeklyCompletedSets,
                supply: futureSupply,
                weekly: hasWeeklyContext
            )
            let rightKey = mvsKey(
                rhs.element,
                completed: weeklyCompletedSets,
                supply: futureSupply,
                weekly: hasWeeklyContext
            )
            if leftKey != rightKey {
                return leftKey.lexicographicallyPrecedes(rightKey)
            }
            if lhs.element.id != rhs.element.id {
                return lhs.element.id < rhs.element.id
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    private static func cappedSlot(_ slot: PlannedExerciseSlot, maxSets: Int) -> PlannedExerciseSlot {
        PlannedExerciseSlot(
            id: slot.id,
            exerciseID: slot.exerciseID,
            exerciseName: slot.exerciseName,
            primaryMuscle: slot.primaryMuscle,
            targetSets: min(slot.targetSets, maxSets),
            minReps: slot.minReps,
            maxReps: slot.maxReps,
            targetRIR: slot.targetRIR,
            priority: slot.priority,
            preferredTechnique: slot.preferredTechnique
        )
    }

    private static func countFutureSlots(
        in remainingDays: [MesocycleDay],
        excludingDayID: String
    ) -> [MuscleGroup: Int] {
        var counts: [MuscleGroup: Int] = [:]
        for day in remainingDays where day.id != excludingDayID {
            for slot in day.slots {
                counts[slot.primaryMuscle, default: 0] += 1
            }
        }
        return counts
    }

    private static func mvsKey(
        _ slot: PlannedExerciseSlot,
        completed: [MuscleGroup: Double],
        supply: [MuscleGroup: Int],
        weekly: Bool
    ) -> [Int] {
        let done = completed[slot.primaryMuscle] ?? 0
        let mv = Double(slot.primaryMuscle.defaultLandmarks.mv)
        let deficit = Int(max(0, mv - done).rounded())
        let future = supply[slot.primaryMuscle] ?? 0
        let urgency = mvsUrgency(done: done, deficit: deficit, future: future, mv: mv, weekly: weekly)
        let sfr = ExerciseCatalog.find(id: slot.exerciseID)?.stimulusToFatigueRatio ?? 3
        let deficitTie = urgency == 0 ? -deficit : 0
        return [urgency, deficitTie, slot.priority, -sfr, future]
    }

    private static func mvsUrgency(
        done _: Double,
        deficit: Int,
        future: Int,
        mv: Double,
        weekly: Bool
    ) -> Int {
        guard weekly else { return 1 }
        if deficit > 0, future == 0, mv > 0 {
            return 0
        }
        if deficit > 0 {
            return 1
        }
        return 2
    }
}
