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
        exerciseID: String,
        replacement: ExerciseDefinition
    ) -> MesocyclePlan {
        let swapped: (MesocycleDay) -> MesocycleDay = { day in
            guard day.dayIndex == dayIndex else {
                return day
            }
            let newSlots = day.slots.map { slot in
                guard slot.exerciseID == exerciseID else {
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
            days: plan.days.map(swapped),
            createdAt: plan.createdAt,
            earlyDeloadTriggered: plan.earlyDeloadTriggered,
            preDeloadDays: plan.preDeloadDays?.map(swapped),
            isCompleted: plan.isCompleted
        )
    }
}
