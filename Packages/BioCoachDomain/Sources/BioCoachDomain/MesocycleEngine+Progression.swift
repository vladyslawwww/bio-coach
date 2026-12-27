import Foundation

public extension MesocycleEngine {
    /// Advances the active day cursor after finishing one planned session.
    static func advanceDay(in plan: MesocyclePlan) -> MesocyclePlan {
        guard !plan.days.isEmpty else {
            return plan
        }
        let nextIndex = (plan.nextDayIndex + 1) % plan.days.count
        return MesocyclePlan(
            id: plan.id,
            name: plan.name,
            template: plan.template,
            totalWeeks: plan.totalWeeks,
            currentWeek: plan.currentWeek,
            nextDayIndex: nextIndex,
            focusMuscles: plan.focusMuscles,
            days: plan.days,
            createdAt: plan.createdAt,
            earlyDeloadTriggered: plan.earlyDeloadTriggered
        )
    }

    /// Advances to the next week, applying RP biofeedback set deltas or deload slashing.
    static func advanceWeek(
        plan: MesocyclePlan,
        adjustments: [MesocycleWeekAdjustment],
        triggerEarlyDeload: Bool = false
    ) -> MesocyclePlan {
        let nextWeek = plan.currentWeek >= plan.totalWeeks ? 1 : plan.currentWeek + 1
        let isFreshBlock = nextWeek == 1
        let earlyDeload = !isFreshBlock && triggerEarlyDeload
        let isDeload = earlyDeload || nextWeek >= plan.totalWeeks
        let nextRIR = targetRIR(week: nextWeek, totalWeeks: plan.totalWeeks, isEarlyDeload: earlyDeload)
        let deltaMap = Dictionary(uniqueKeysWithValues: adjustments.map { ($0.muscleGroup, $0.setDelta) })
        let updatedDays = plan.days.map { day in
            let updatedSlots = day.slots.map { slot in
                updatedSlot(
                    slot,
                    isFreshBlock: isFreshBlock,
                    isDeload: isDeload,
                    nextRIR: nextRIR,
                    delta: deltaMap[slot.primaryMuscle] ?? 0
                )
            }
            return MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: updatedSlots)
        }
        return MesocyclePlan(
            id: plan.id,
            name: plan.name,
            template: plan.template,
            totalWeeks: plan.totalWeeks,
            currentWeek: nextWeek,
            nextDayIndex: 0,
            focusMuscles: plan.focusMuscles,
            days: updatedDays,
            createdAt: plan.createdAt,
            earlyDeloadTriggered: earlyDeload
        )
    }

    /// Replaces one planned exercise slot with a safer or preferred catalog movement.
    static func swapExercise(
        in plan: MesocyclePlan,
        dayIndex: Int,
        slotID: String,
        replacement: ExerciseDefinition
    ) -> MesocyclePlan {
        let updatedDays = plan.days.map { day in
            guard day.dayIndex == dayIndex else {
                return day
            }
            let newSlots = day.slots.map { slot in
                guard slot.id == slotID else {
                    return slot
                }
                return PlannedExerciseSlot(
                    id: slot.id,
                    exerciseID: replacement.id,
                    exerciseName: replacement.name,
                    primaryMuscle: replacement.primaryMuscle,
                    targetSets: slot.targetSets,
                    minReps: replacement.minReps,
                    maxReps: replacement.maxReps,
                    targetRIR: slot.targetRIR,
                    priority: slot.priority,
                    preferredTechnique: slot.preferredTechnique
                )
            }
            return MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: newSlots)
        }
        return MesocyclePlan(
            id: plan.id,
            name: plan.name,
            template: plan.template,
            totalWeeks: plan.totalWeeks,
            currentWeek: plan.currentWeek,
            nextDayIndex: plan.nextDayIndex,
            focusMuscles: plan.focusMuscles,
            days: updatedDays,
            createdAt: plan.createdAt,
            earlyDeloadTriggered: plan.earlyDeloadTriggered
        )
    }

    private static func updatedSlot(
        _ slot: PlannedExerciseSlot,
        isFreshBlock: Bool,
        isDeload: Bool,
        nextRIR: Int,
        delta: Int
    ) -> PlannedExerciseSlot {
        let nextSets: Int = if isDeload {
            max(1, slot.targetSets / 2)
        } else if isFreshBlock {
            min(max(slot.targetSets, 2), 3)
        } else {
            min(max(slot.targetSets + delta, 1), 6)
        }
        return PlannedExerciseSlot(
            id: slot.id,
            exerciseID: slot.exerciseID,
            exerciseName: slot.exerciseName,
            primaryMuscle: slot.primaryMuscle,
            targetSets: nextSets,
            minReps: slot.minReps,
            maxReps: slot.maxReps,
            targetRIR: nextRIR,
            priority: slot.priority,
            preferredTechnique: isDeload ? .straight : slot.preferredTechnique
        )
    }
}
