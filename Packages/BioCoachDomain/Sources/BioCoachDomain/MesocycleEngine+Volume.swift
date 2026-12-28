import Foundation

extension MesocycleEngine {
    static func applyTargetRIR(
        _ targetRIR: Int,
        to days: [MesocycleDay],
        isDeload: Bool
    ) -> [MesocycleDay] {
        days.map { day in
            let slots = day.slots.map { slot in
                PlannedExerciseSlot(
                    id: slot.id,
                    exerciseID: slot.exerciseID,
                    exerciseName: slot.exerciseName,
                    primaryMuscle: slot.primaryMuscle,
                    targetSets: slot.targetSets,
                    minReps: slot.minReps,
                    maxReps: slot.maxReps,
                    targetRIR: targetRIR,
                    priority: slot.priority,
                    preferredTechnique: isDeload ? .straight : slot.preferredTechnique
                )
            }
            return MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: slots)
        }
    }

    static func slashedForDeload(days: [MesocycleDay], targetRIR: Int) -> [MesocycleDay] {
        days.map { day in
            let slots = day.slots.map { slot in
                PlannedExerciseSlot(
                    id: slot.id,
                    exerciseID: slot.exerciseID,
                    exerciseName: slot.exerciseName,
                    primaryMuscle: slot.primaryMuscle,
                    targetSets: max(1, slot.targetSets / 2),
                    minReps: slot.minReps,
                    maxReps: slot.maxReps,
                    targetRIR: targetRIR,
                    priority: slot.priority,
                    preferredTechnique: .straight
                )
            }
            return MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: slots)
        }
    }

    /// Distributes each muscle's weekly set delta ONCE across all weekly slots bounded by MV..MRV.
    static func distributeWeeklyDeltas(
        _ adjustments: [MesocycleWeekAdjustment],
        across days: [MesocycleDay],
        targetRIR: Int
    ) -> [MesocycleDay] {
        var mutableSlots = days.map(\.slots)
        for adjustment in adjustments where adjustment.setDelta != 0 {
            applyMuscleDelta(adjustment, slotsByDay: &mutableSlots)
        }
        return zip(days, mutableSlots).map { day, slots in
            let updated = slots.map { slot in
                PlannedExerciseSlot(
                    id: slot.id,
                    exerciseID: slot.exerciseID,
                    exerciseName: slot.exerciseName,
                    primaryMuscle: slot.primaryMuscle,
                    targetSets: slot.targetSets,
                    minReps: slot.minReps,
                    maxReps: slot.maxReps,
                    targetRIR: targetRIR,
                    priority: slot.priority,
                    preferredTechnique: slot.preferredTechnique
                )
            }
            return MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: updated)
        }
    }

    private static func applyMuscleDelta(
        _ adjustment: MesocycleWeekAdjustment,
        slotsByDay: inout [[PlannedExerciseSlot]]
    ) {
        let positions = slotPositions(for: adjustment.muscleGroup, in: slotsByDay)
        guard !positions.isEmpty else {
            return
        }
        let landmarks = adjustment.muscleGroup.defaultLandmarks
        let currentTotal = positions.reduce(0) { $0 + slotsByDay[$1.day][$1.slot].targetSets }
        let minFloor = max(positions.count, min(currentTotal, landmarks.mv))
        let desired = adjustment.setDelta > 0
            ? min(currentTotal + adjustment.setDelta, max(currentTotal, landmarks.mrv))
            : max(currentTotal + adjustment.setDelta, minFloor)
        var remaining = desired - currentTotal
        while remaining != 0 {
            let step = remaining.signum()
            guard let target = nextSlotToAdjust(positions: positions, step: step, in: slotsByDay) else {
                break
            }
            let current = slotsByDay[target.day][target.slot]
            slotsByDay[target.day][target.slot] = PlannedExerciseSlot(
                id: current.id,
                exerciseID: current.exerciseID,
                exerciseName: current.exerciseName,
                primaryMuscle: current.primaryMuscle,
                targetSets: current.targetSets + step,
                minReps: current.minReps,
                maxReps: current.maxReps,
                targetRIR: current.targetRIR,
                priority: current.priority,
                preferredTechnique: current.preferredTechnique
            )
            remaining -= step
        }
    }

    private static func slotPositions(
        for muscle: MuscleGroup,
        in slotsByDay: [[PlannedExerciseSlot]]
    ) -> [(day: Int, slot: Int)] {
        var result: [(day: Int, slot: Int)] = []
        for dayIdx in slotsByDay.indices {
            for slotIdx in slotsByDay[dayIdx].indices
                where slotsByDay[dayIdx][slotIdx].primaryMuscle == muscle
            {
                result.append((dayIdx, slotIdx))
            }
        }
        return result
    }

    private static func nextSlotToAdjust(
        positions: [(day: Int, slot: Int)],
        step: Int,
        in slotsByDay: [[PlannedExerciseSlot]]
    ) -> (day: Int, slot: Int)? {
        let eligible = positions.filter { pos in
            let sets = slotsByDay[pos.day][pos.slot].targetSets
            return step.signum() == 1 ? sets < 6 : sets > 1
        }
        return eligible.min { lhs, rhs in
            let leftSets = slotsByDay[lhs.day][lhs.slot].targetSets
            let rightSets = slotsByDay[rhs.day][rhs.slot].targetSets
            if step.signum() == 1 {
                return min(leftSets, rightSets) == leftSets
            }
            return max(leftSets, rightSets) == leftSets
        }
    }
}
