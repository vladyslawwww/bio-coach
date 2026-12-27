public import Foundation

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
            earlyDeloadTriggered: plan.earlyDeloadTriggered,
            preDeloadDays: plan.preDeloadDays,
            isCompleted: plan.isCompleted
        )
    }

    /// Updates block settings while preserving week and day progress when keeping the same split.
    static func updateSettings(
        plan: MesocyclePlan,
        template: MesocycleSplitTemplate,
        totalWeeks: Int,
        focusMuscles: [MuscleGroup],
        createdAt: Date
    ) -> MesocyclePlan {
        guard plan.template == template else {
            return buildPlan(
                template: template,
                totalWeeks: totalWeeks,
                focusMuscles: focusMuscles,
                createdAt: createdAt,
                id: plan.id
            )
        }
        let clampedTotal = min(max(totalWeeks, 4), 8)
        let preservedWeek = min(plan.currentWeek, clampedTotal)
        let enteringScheduledDeload = preservedWeek >= clampedTotal
        let wasDeloading = plan.isDeloadWeek
        let nextRIR = targetRIR(
            week: preservedWeek,
            totalWeeks: clampedTotal,
            isEarlyDeload: !enteringScheduledDeload && plan.earlyDeloadTriggered
        )
        let keepsDeload = enteringScheduledDeload || plan.earlyDeloadTriggered
        let baseDays = wasDeloading && !keepsDeload ? (plan.preDeloadDays ?? plan.days) : plan.days
        let updatedDays: [MesocycleDay] = if enteringScheduledDeload, !wasDeloading {
            slashedForDeload(days: plan.days, targetRIR: nextRIR)
        } else {
            applyTargetRIR(nextRIR, to: baseDays, isDeload: keepsDeload)
        }
        let savedPreDeload: [MesocycleDay]? = if enteringScheduledDeload {
            wasDeloading ? plan.preDeloadDays : plan.days
        } else {
            plan.earlyDeloadTriggered ? plan.preDeloadDays : nil
        }
        return MesocyclePlan(
            id: plan.id,
            name: plan.name,
            template: plan.template,
            totalWeeks: clampedTotal,
            currentWeek: preservedWeek,
            nextDayIndex: (enteringScheduledDeload && !wasDeloading) ? 0 : plan.nextDayIndex,
            focusMuscles: focusMuscles,
            days: updatedDays,
            createdAt: plan.createdAt,
            earlyDeloadTriggered: !enteringScheduledDeload && plan.earlyDeloadTriggered,
            preDeloadDays: savedPreDeload,
            isCompleted: false
        )
    }

    /// Advances to the next week, distributing each muscle's weekly set delta once within MEV-MRV.
    static func advanceWeek(
        plan: MesocyclePlan,
        adjustments: [MesocycleWeekAdjustment],
        triggerEarlyDeload: Bool = false
    ) -> MesocyclePlan {
        if plan.currentWeek >= plan.totalWeeks, !plan.earlyDeloadTriggered {
            return MesocyclePlan(
                id: plan.id,
                name: plan.name,
                template: plan.template,
                totalWeeks: plan.totalWeeks,
                currentWeek: plan.totalWeeks,
                nextDayIndex: 0,
                focusMuscles: plan.focusMuscles,
                days: plan.days,
                createdAt: plan.createdAt,
                earlyDeloadTriggered: false,
                preDeloadDays: nil,
                isCompleted: true
            )
        }
        let nextWeek = min(plan.currentWeek + 1, plan.totalWeeks)
        let isScheduledDeload = nextWeek >= plan.totalWeeks
        let earlyDeload = !isScheduledDeload && triggerEarlyDeload
        let isDeload = earlyDeload || isScheduledDeload
        let nextRIR = targetRIR(week: nextWeek, totalWeeks: plan.totalWeeks, isEarlyDeload: earlyDeload)
        let sourceDays = plan.earlyDeloadTriggered ? (plan.preDeloadDays ?? plan.days) : plan.days
        let savedPreDeload = earlyDeload ? sourceDays : nil
        let adjustedDays: [MesocycleDay] = if isDeload {
            slashedForDeload(days: sourceDays, targetRIR: nextRIR)
        } else {
            distributeWeeklyDeltas(adjustments, across: sourceDays, targetRIR: nextRIR)
        }
        return MesocyclePlan(
            id: plan.id,
            name: plan.name,
            template: plan.template,
            totalWeeks: plan.totalWeeks,
            currentWeek: nextWeek,
            nextDayIndex: 0,
            focusMuscles: plan.focusMuscles,
            days: adjustedDays,
            createdAt: plan.createdAt,
            earlyDeloadTriggered: earlyDeload,
            preDeloadDays: savedPreDeload,
            isCompleted: false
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
            earlyDeloadTriggered: plan.earlyDeloadTriggered,
            preDeloadDays: plan.preDeloadDays,
            isCompleted: plan.isCompleted
        )
    }
}
