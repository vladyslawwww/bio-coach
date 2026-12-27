public import Foundation

/// Pure deterministic generator and progression controller for hypertrophy mesocycles.
public enum MesocycleEngine {
    public static let deloadTargetRIR = 4
    public static let defaultMVSMaxExercises = 3
    public static let defaultMVSSetsPerExercise = 2

    /// Computes target RIR for a week (ramps 3 down to 0 across accumulation, 4 on deload).
    public static func targetRIR(
        week: Int,
        totalWeeks: Int,
        isEarlyDeload: Bool = false
    ) -> Int {
        let clampedTotal = min(max(totalWeeks, 4), 8)
        let clampedWeek = min(max(week, 1), clampedTotal)
        if isEarlyDeload || clampedWeek >= clampedTotal {
            return deloadTargetRIR
        }
        let accumulationWeeks = clampedTotal - 1
        let progress = Double(clampedWeek - 1) / Double(accumulationWeeks - 1)
        let scaled = 3.0 * (1.0 - progress)
        return min(max(Int(scaled.rounded()), 0), 3)
    }

    /// Generates a science-based mesocycle starting near MEV with optional muscle focus.
    public static func buildPlan(
        template: MesocycleSplitTemplate,
        totalWeeks: Int = 5,
        focusMuscles: [MuscleGroup] = [],
        name: String? = nil,
        createdAt: Date,
        id: UUID = UUID()
    ) -> MesocyclePlan {
        let clampedWeeks = min(max(totalWeeks, 4), 8)
        let weekOneRIR = targetRIR(week: 1, totalWeeks: clampedWeeks)
        let focusSet = Set(focusMuscles)
        let specs = dayBlueprints(for: template)
        let days = specs.enumerated().map { index, blueprint in
            let slots = blueprint.exercises.enumerated().map { slotIdx, spec in
                makeSlot(
                    dayIndex: index,
                    slotIndex: slotIdx,
                    spec: spec,
                    focusSet: focusSet,
                    targetRIR: weekOneRIR
                )
            }
            return MesocycleDay(
                id: "day-\(index + 1)",
                dayIndex: index,
                title: blueprint.title,
                slots: slots
            )
        }
        return MesocyclePlan(
            id: id,
            name: name ?? "\(template.displayName) Block",
            template: template,
            totalWeeks: clampedWeeks,
            currentWeek: 1,
            nextDayIndex: 0,
            focusMuscles: focusMuscles,
            days: days,
            createdAt: createdAt,
            earlyDeloadTriggered: false
        )
    }

    /// Compresses a planned day into a 15-minute ADHD Minimum Viable Session preserving MV.
    public static func compressForMVS(
        day: MesocycleDay,
        maxExercises: Int = defaultMVSMaxExercises
    ) -> MesocycleDay {
        let limit = max(1, maxExercises)
        let ordered = day.slots.sorted { lhs, rhs in
            if lhs.priority != rhs.priority {
                return lhs.priority < rhs.priority
            }
            let lhsSFR = ExerciseCatalog.find(id: lhs.exerciseID)?.stimulusToFatigueRatio ?? 3
            let rhsSFR = ExerciseCatalog.find(id: rhs.exerciseID)?.stimulusToFatigueRatio ?? 3
            if lhsSFR != rhsSFR {
                return lhsSFR > rhsSFR
            }
            return lhs.id < rhs.id
        }
        let compressed = ordered.prefix(limit).map { slot in
            PlannedExerciseSlot(
                id: slot.id,
                exerciseID: slot.exerciseID,
                exerciseName: slot.exerciseName,
                primaryMuscle: slot.primaryMuscle,
                targetSets: min(slot.targetSets, defaultMVSSetsPerExercise),
                minReps: slot.minReps,
                maxReps: slot.maxReps,
                targetRIR: slot.targetRIR,
                priority: slot.priority,
                preferredTechnique: slot.preferredTechnique
            )
        }
        return MesocycleDay(
            id: day.id,
            dayIndex: day.dayIndex,
            title: "\(day.title) (15-min MVS)",
            slots: compressed
        )
    }
}
