public import Foundation

/// Proven science-based hypertrophy training split templates.
public enum MesocycleSplitTemplate: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case fullBody3x
    case upperLower4x
    case upperLowerArms5x
    case pushPullLegs6x
    case adhdMVS3x

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .fullBody3x: "Full Body 3x"
        case .upperLower4x: "Upper / Lower 4x"
        case .upperLowerArms5x: "Upper / Lower + Arms 5x"
        case .pushPullLegs6x: "Push / Pull / Legs 6x"
        case .adhdMVS3x: "ADHD 3-Day MVS Hypertrophy"
        }
    }

    public var daysPerWeek: Int {
        switch self {
        case .fullBody3x, .adhdMVS3x: 3
        case .upperLower4x: 4
        case .upperLowerArms5x: 5
        case .pushPullLegs6x: 6
        }
    }
}

/// One exercise slot inside a planned mesocycle training day.
public struct PlannedExerciseSlot: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let exerciseID: String
    public let exerciseName: String
    public let primaryMuscle: MuscleGroup
    public let targetSets: Int
    public let minReps: Int
    public let maxReps: Int
    public let targetRIR: Int
    /// Priority rank (1 = core lift kept in ADHD MVS compression, 3 = accessory).
    public let priority: Int
    public let preferredTechnique: SetTechnique

    public init(
        id: String,
        exerciseID: String,
        exerciseName: String,
        primaryMuscle: MuscleGroup,
        targetSets: Int,
        minReps: Int,
        maxReps: Int,
        targetRIR: Int,
        priority: Int = 2,
        preferredTechnique: SetTechnique = .straight
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.primaryMuscle = primaryMuscle
        self.targetSets = max(1, targetSets)
        self.minReps = max(1, minReps)
        self.maxReps = max(self.minReps, maxReps)
        self.targetRIR = min(max(targetRIR, 0), 5)
        self.priority = min(max(priority, 1), 3)
        self.preferredTechnique = preferredTechnique
    }
}

/// One training day in a weekly microcycle.
public struct MesocycleDay: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let dayIndex: Int
    public let title: String
    public let slots: [PlannedExerciseSlot]

    public init(id: String, dayIndex: Int, title: String, slots: [PlannedExerciseSlot]) {
        self.id = id
        self.dayIndex = max(0, dayIndex)
        self.title = title
        self.slots = slots
    }

    public var totalTargetSets: Int {
        slots.reduce(0) { $0 + $1.targetSets }
    }
}

/// Multi-week hypertrophy mesocycle plan with RIR wave and deload scheduling.
public struct MesocyclePlan: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let template: MesocycleSplitTemplate
    public let totalWeeks: Int
    public let currentWeek: Int
    public let nextDayIndex: Int
    public let focusMuscles: [MuscleGroup]
    public let days: [MesocycleDay]
    public let createdAt: Date
    public let earlyDeloadTriggered: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        template: MesocycleSplitTemplate,
        totalWeeks: Int = 5,
        currentWeek: Int = 1,
        nextDayIndex: Int = 0,
        focusMuscles: [MuscleGroup] = [],
        days: [MesocycleDay],
        createdAt: Date,
        earlyDeloadTriggered: Bool = false
    ) {
        let clampedTotal = min(max(totalWeeks, 4), 8)
        let clampedWeek = min(max(currentWeek, 1), clampedTotal)
        self.id = id
        self.name = name
        self.template = template
        self.totalWeeks = clampedTotal
        self.currentWeek = clampedWeek
        self.nextDayIndex = days.isEmpty ? 0 : abs(nextDayIndex) % days.count
        self.focusMuscles = focusMuscles
        self.days = days
        self.createdAt = createdAt
        self.earlyDeloadTriggered = earlyDeloadTriggered
    }

    public var isDeloadWeek: Bool {
        earlyDeloadTriggered || currentWeek >= totalWeeks
    }

    public var targetRIR: Int {
        MesocycleEngine.targetRIR(
            week: currentWeek,
            totalWeeks: totalWeeks,
            isEarlyDeload: earlyDeloadTriggered
        )
    }

    public var nextDay: MesocycleDay? {
        guard days.indices.contains(nextDayIndex) else {
            return days.first
        }
        return days[nextDayIndex]
    }
}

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
