public enum GoalPhase: String, Codable, Equatable, Sendable {
    case muscleGain
    case maintenance
    case fatLoss
}

public struct GoalTargetBounds: Codable, Equatable, Sendable {
    public let lower: Double
    public let upper: Double

    public init(lower: Double, upper: Double) {
        let values = [lower, upper].filter(\.isFinite).sorted()
        self.lower = values.first ?? 0
        self.upper = values.last ?? 0
    }

    public func contains(_ value: Double) -> Bool {
        value.isFinite && (lower ... upper).contains(value)
    }

    public func clamp(_ value: Double) -> Double {
        min(max(value.isFinite ? value : lower, lower), upper)
    }
}

/// User-configured goal context and permissible target range.
public struct LongTermGoalConfiguration: Codable, Equatable, Sendable {
    public let goalName: String
    public let desiredPhase: GoalPhase
    public let activePhase: GoalPhase
    public let activeTarget: Double
    public let targetUnit: String
    public let targetBounds: GoalTargetBounds
    public let targetStep: Double

    public init(
        goalName: String,
        desiredPhase: GoalPhase,
        activePhase: GoalPhase,
        activeTarget: Double,
        targetUnit: String,
        targetBounds: GoalTargetBounds,
        targetStep: Double
    ) {
        self.goalName = goalName
        self.desiredPhase = desiredPhase
        self.activePhase = activePhase
        self.activeTarget = targetBounds.clamp(activeTarget)
        self.targetUnit = targetUnit
        self.targetBounds = targetBounds
        self.targetStep = targetStep.isFinite ? max(0, targetStep) : 0
    }
}

public struct GoalStrategyMilestone: Codable, Equatable, Sendable {
    public let month: Int
    public let description: String

    public init(month: Int, description: String) {
        self.month = min(max(month, 1), 12)
        self.description = description
    }
}

/// Review-only proposal. Creating one never changes the active strategy.
public struct GoalStrategyProposal: Codable, Equatable, Sendable {
    public let id: String
    public let sourceRevision: String
    public let phase: GoalPhase
    public let target: Double
    public let targetUnit: String
    public let evidence: String
    public let uncertainty: String
    public let milestones: [GoalStrategyMilestone]

    public init(
        id: String,
        sourceRevision: String,
        phase: GoalPhase,
        target: Double,
        targetUnit: String,
        evidence: String,
        uncertainty: String,
        milestones: [GoalStrategyMilestone]
    ) {
        self.id = id
        self.sourceRevision = sourceRevision
        self.phase = phase
        self.target = target
        self.targetUnit = targetUnit
        self.evidence = evidence
        self.uncertainty = uncertainty
        self.milestones = milestones
    }
}

/// Active phase and target remain unchanged until a current proposal is explicitly approved.
public struct GoalStrategyState: Codable, Equatable, Sendable {
    public let activePhase: GoalPhase
    public let activeTarget: Double
    public let pendingProposal: GoalStrategyProposal?

    public init(activePhase: GoalPhase, activeTarget: Double, pendingProposal: GoalStrategyProposal? = nil) {
        self.activePhase = activePhase
        self.activeTarget = activeTarget
        self.pendingProposal = pendingProposal
    }

    public func approving(proposalID: String, currentRevision: String) -> Self {
        guard
            let pendingProposal,
            pendingProposal.id == proposalID,
            pendingProposal.sourceRevision == currentRevision
        else { return self }
        return Self(activePhase: pendingProposal.phase, activeTarget: pendingProposal.target)
    }
}
