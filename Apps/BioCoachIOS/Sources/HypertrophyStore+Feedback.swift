import BioCoachAnalytics
import BioCoachDomain
import Foundation

struct PendingPlannedCompletion: Sendable {
    let entries: [MuscleBiofeedback]
    let weeklySets: [MuscleGroup: Double]
    let context: PlannedMesocycleSession
}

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
        context: PlannedMesocycleSession?,
        now: Date = Date()
    ) async {
        let report = HypertrophyVolumeEngine.summarize(sessions: history, referenceDate: now)
        let muscles = trainedMuscles(in: session.sets)
        let normalizedSoreness = min(max(fallbackSoreness, 1), 4)
        let entries = muscles.map { muscle -> MuscleBiofeedback in
            sessionFeedback[muscle] ?? MuscleBiofeedback(
                muscleGroup: muscle,
                soreness: normalizedSoreness,
                pump: 3,
                jointPain: 1,
                workload: 2
            )
        }
        guard let context else {
            clearSessionFeedback()
            mergeMicrocycleFeedback(entries, weeklySets: report.effectiveSetsByMuscle)
            return
        }
        let completion = PendingPlannedCompletion(
            entries: entries,
            weeklySets: report.effectiveSetsByMuscle,
            context: context
        )
        await applyPlannedCompletion(completion)
    }

    func retryPendingCompletion() async {
        guard let pendingCompletion else { return }
        await applyPlannedCompletion(pendingCompletion)
    }

    private func applyPlannedCompletion(_ completion: PendingPlannedCompletion) async {
        var didAdvancePlan = false
        let saved = await enqueuePlanMutation { current in
            guard let plan = current, completion.context.matches(plan) else {
                return (current, false)
            }
            didAdvancePlan = true
            return (MesocycleEngine.advanceDay(in: plan), false)
        }
        if saved {
            if didAdvancePlan {
                mergeMicrocycleFeedback(completion.entries, weeklySets: completion.weeklySets)
            }
            pendingCompletion = nil
            clearSessionFeedback()
        } else {
            pendingCompletion = completion
        }
    }

    func mergeMicrocycleFeedback(
        _ entries: [MuscleBiofeedback],
        weeklySets: [MuscleGroup: Double]
    ) {
        for entry in entries {
            if let existing = microcycleFeedback[entry.muscleGroup] {
                microcycleFeedback[entry.muscleGroup] = MuscleBiofeedback(
                    muscleGroup: entry.muscleGroup,
                    soreness: max(existing.soreness, entry.soreness),
                    pump: min(existing.pump, entry.pump),
                    jointPain: max(existing.jointPain, entry.jointPain),
                    workload: max(existing.workload, entry.workload)
                )
            } else {
                microcycleFeedback[entry.muscleGroup] = entry
            }
        }
        let ordered = microcycleFeedback.values.sorted { $0.muscleGroup.rawValue < $1.muscleGroup.rawValue }
        latestAdjustments = MesocycleAutoregulationEngine.evaluate(
            feedback: ordered,
            weeklySetsByMuscle: weeklySets
        )
        earlyDeloadRecommended = MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(
            adjustments: latestAdjustments
        )
    }

    func resetMicrocycleFeedback() {
        microcycleFeedback = [:]
        latestAdjustments = []
        earlyDeloadRecommended = false
    }
}
