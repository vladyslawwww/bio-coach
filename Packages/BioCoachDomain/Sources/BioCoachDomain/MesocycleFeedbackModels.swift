import Foundation

/// Post-session per-muscle biofeedback ratings (1 to 4 scale) driving weekly volume autoregulation.
public struct MuscleBiofeedback: Codable, Equatable, Sendable {
    public let muscleGroup: MuscleGroup
    /// 1 = never sore, 2 = healed in time, 3 = healed right before session, 4 = still sore.
    public let soreness: Int
    /// 1 = no pump, 2 = mild pump, 3 = strong pump, 4 = skin-splitting pump.
    public let pump: Int
    /// 1 = none, 2 = mild discomfort, 3 = moderate pain (swap), 4 = sharp pain (swap + deload).
    public let jointPain: Int
    /// 1 = easy, 2 = sweet spot, 3 = hard, 4 = pushed past limit.
    public let workload: Int

    public init(
        muscleGroup: MuscleGroup,
        soreness: Int,
        pump: Int,
        jointPain: Int,
        workload: Int
    ) {
        self.muscleGroup = muscleGroup
        self.soreness = min(max(soreness, 1), 4)
        self.pump = min(max(pump, 1), 4)
        self.jointPain = min(max(jointPain, 1), 4)
        self.workload = min(max(workload, 1), 4)
    }
}

/// Deterministic autoregulation output for one muscle group heading into the next microcycle.
public struct MesocycleWeekAdjustment: Codable, Equatable, Sendable {
    public let muscleGroup: MuscleGroup
    public let setDelta: Int
    public let recommendsSwap: Bool
    public let recommendsDeload: Bool
    public let rationale: String

    public init(
        muscleGroup: MuscleGroup,
        setDelta: Int,
        recommendsSwap: Bool,
        recommendsDeload: Bool,
        rationale: String
    ) {
        self.muscleGroup = muscleGroup
        self.setDelta = min(max(setDelta, -2), 2)
        self.recommendsSwap = recommendsSwap
        self.recommendsDeload = recommendsDeload
        self.rationale = rationale
    }
}
