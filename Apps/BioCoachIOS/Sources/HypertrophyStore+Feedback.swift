import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension HypertrophyStore {
    func trainedMuscles(in sets: [ExerciseSetLog]) -> [MuscleGroup] {
        let unique = Set(sets.compactMap { set in
            ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle ?? set.muscleGroup
        })
        return unique.sorted { $0.rawValue < $1.rawValue }
    }

    func activeFeedbackMuscle(for sets: [ExerciseSetLog]) -> MuscleGroup? {
        let muscles = trainedMuscles(in: sets)
        if let selected = selectedFeedbackMuscle, muscles.contains(selected) {
            return selected
        }
        return muscles.first
    }

    func feedback(for muscle: MuscleGroup) -> MuscleBiofeedback {
        sessionFeedback[muscle] ?? MuscleBiofeedback(
            muscleGroup: muscle,
            soreness: 2,
            pump: 3,
            jointPain: 1,
            workload: 2
        )
    }

    func updateFeedback(
        for muscle: MuscleGroup,
        soreness: Int? = nil,
        pump: Int? = nil,
        jointPain: Int? = nil,
        workload: Int? = nil
    ) {
        let current = feedback(for: muscle)
        sessionFeedback[muscle] = MuscleBiofeedback(
            muscleGroup: muscle,
            soreness: soreness ?? current.soreness,
            pump: pump ?? current.pump,
            jointPain: jointPain ?? current.jointPain,
            workload: workload ?? current.workload
        )
    }

    var hasElevatedJointPain: Bool {
        sessionFeedback.values.contains { $0.jointPain >= 3 }
    }

    func recordSessionBiofeedback(
        session: WorkoutSession,
        history: [WorkoutSession],
        fallbackSoreness: Int,
        now: Date = Date()
    ) async {
        let report = HypertrophyVolumeEngine.summarize(sessions: history, referenceDate: now)
        let muscles = trainedMuscles(in: session.sets)
        let normalizedSoreness = min(max(fallbackSoreness, 1), 4)
        let entries = muscles.map { muscle -> MuscleBiofeedback in
            if let explicit = sessionFeedback[muscle] {
                return explicit
            }
            return MuscleBiofeedback(
                muscleGroup: muscle,
                soreness: normalizedSoreness,
                pump: 3,
                jointPain: 1,
                workload: 2
            )
        }
        mergeMicrocycleFeedback(entries, weeklySets: report.effectiveSetsByMuscle)
        if
            let plan = mesocycle,
            let context = activePlannedContext,
            context.planID == plan.id,
            context.week == plan.currentWeek,
            context.dayIndex == plan.nextDayIndex
        {
            let advanced = MesocycleEngine.advanceDay(in: plan)
            _ = await commitPlan(advanced)
        }
        clearActivePlannedSession()
    }
}
