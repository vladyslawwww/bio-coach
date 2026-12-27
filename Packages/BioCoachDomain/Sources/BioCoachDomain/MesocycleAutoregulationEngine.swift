import Foundation

/// RP-style deterministic autoregulation translating muscle biofeedback into weekly set deltas.
public enum MesocycleAutoregulationEngine {
    /// Evaluates per-muscle biofeedback against current weekly sets and volume landmarks.
    public static func evaluate(
        feedback: [MuscleBiofeedback],
        weeklySetsByMuscle: [MuscleGroup: Double],
        customLandmarks: [MuscleGroup: VolumeLandmarks] = [:]
    ) -> [MesocycleWeekAdjustment] {
        feedback.map { entry in
            let landmarks = customLandmarks[entry.muscleGroup] ?? entry.muscleGroup.defaultLandmarks
            let currentSets = weeklySetsByMuscle[entry.muscleGroup] ?? 0
            return evaluateMuscle(entry, currentSets: currentSets, landmarks: landmarks)
        }
    }

    /// True when systemic fatigue or multiple muscles hitting MRV warrant an early deload week.
    public static func shouldTriggerEarlyDeload(
        adjustments: [MesocycleWeekAdjustment]
    ) -> Bool {
        guard !adjustments.isEmpty else {
            return false
        }
        let deloadVotes = adjustments.count(where: \.recommendsDeload)
        if deloadVotes >= 2 {
            return true
        }
        return adjustments.count == 1 && deloadVotes == 1
    }

    private static func evaluateMuscle(
        _ entry: MuscleBiofeedback,
        currentSets: Double,
        landmarks: VolumeLandmarks
    ) -> MesocycleWeekAdjustment {
        if entry.jointPain >= 4 {
            return MesocycleWeekAdjustment(
                muscleGroup: entry.muscleGroup,
                setDelta: -1,
                recommendsSwap: true,
                recommendsDeload: true,
                rationale: "Sharp joint pain reported. Swap to a low-stress movement and deload."
            )
        }
        if entry.jointPain == 3 {
            let needsDeload = requiresDeload(entry, currentSets: currentSets, landmarks: landmarks)
            return MesocycleWeekAdjustment(
                muscleGroup: entry.muscleGroup,
                setDelta: needsDeload ? -1 : 0,
                recommendsSwap: true,
                recommendsDeload: needsDeload,
                rationale: needsDeload
                    ? "Swap to a low-stress movement and deload for accumulated fatigue."
                    : "Moderate joint pain reported. Hold sets and swap to a higher-SFR option."
            )
        }
        return evaluateRecoveryAndVolume(entry, currentSets: currentSets, landmarks: landmarks)
    }

    private static func requiresDeload(
        _ entry: MuscleBiofeedback, currentSets: Double, landmarks: VolumeLandmarks
    ) -> Bool {
        currentSets >= Double(landmarks.mrv) || (entry.soreness >= 4 && entry.workload >= 4)
    }

    private static func evaluateRecoveryAndVolume(
        _ entry: MuscleBiofeedback,
        currentSets: Double,
        landmarks: VolumeLandmarks
    ) -> MesocycleWeekAdjustment {
        if requiresDeload(entry, currentSets: currentSets, landmarks: landmarks) {
            return adjustment(
                entry.muscleGroup,
                delta: -1,
                deload: true,
                rationale: "Volume reached MRV or fatigue exceeded recovery. Trim 1 set and plan deload."
            )
        }
        if entry.soreness >= 3 || entry.workload >= 4 {
            return adjustment(
                entry.muscleGroup,
                delta: 0,
                rationale: "Recovery is tight. Hold weekly sets steady until soreness settles."
            )
        }
        if currentSets >= Double(landmarks.mavHigh) {
            return adjustment(
                entry.muscleGroup,
                delta: 0,
                rationale: "Weekly sets already sit at the top of MAV. Hold volume and progress load."
            )
        }
        return evaluateGrowthAddition(entry, currentSets: currentSets, landmarks: landmarks)
    }

    private static func evaluateGrowthAddition(
        _ entry: MuscleBiofeedback,
        currentSets: Double,
        landmarks: VolumeLandmarks
    ) -> MesocycleWeekAdjustment {
        if entry.soreness == 1, entry.workload == 1, currentSets < Double(landmarks.mavLow) {
            return adjustment(
                entry.muscleGroup,
                delta: 2,
                rationale: "Minimal soreness and easy workload below MAV. Add 2 sets next week."
            )
        }
        if entry.workload <= 2 || (entry.workload == 3 && entry.pump >= 3) {
            return adjustment(
                entry.muscleGroup,
                delta: 1,
                rationale: "Strong recovery and productive pump inside MEV-MAV. Add 1 set next week."
            )
        }
        return adjustment(
            entry.muscleGroup,
            delta: 0,
            rationale: "Workload matched recovery. Keep sets steady and push reps or load."
        )
    }

    private static func adjustment(
        _ muscle: MuscleGroup,
        delta: Int,
        swap: Bool = false,
        deload: Bool = false,
        rationale: String
    ) -> MesocycleWeekAdjustment {
        MesocycleWeekAdjustment(
            muscleGroup: muscle,
            setDelta: delta,
            recommendsSwap: swap,
            recommendsDeload: deload,
            rationale: rationale
        )
    }
}
