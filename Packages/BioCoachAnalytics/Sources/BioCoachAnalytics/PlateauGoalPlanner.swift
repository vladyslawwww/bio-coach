public import BioCoachDomain
import Foundation

public struct PlateauGoalReview: Equatable, Sendable {
    public let proposal: GoalStrategyProposal?
    public let explanation: String

    public init(proposal: GoalStrategyProposal?, explanation: String) {
        self.proposal = proposal
        self.explanation = explanation
    }
}

public struct PlateauGoalEvidence: Equatable, Sendable {
    public let strengthValues: [Double]
    public let completedSessions: Int
    public let plannedSessions: Int
    public let currentStrengthScore: Int
    public let historyRevision: String

    public init(
        strengthValues: [Double],
        completedSessions: Int,
        plannedSessions: Int,
        currentStrengthScore: Int,
        historyRevision: String
    ) {
        self.strengthValues = strengthValues
        self.completedSessions = completedSessions
        self.plannedSessions = plannedSessions
        self.currentStrengthScore = currentStrengthScore
        self.historyRevision = historyRevision
    }
}

/// Reviews a strength trend against explicit adherence and user-configured goal bounds.
public enum PlateauGoalPlanner {
    public struct EvidenceThresholds: Equatable, Sendable {
        public let minimumMeasurements: Int
        public let minimumPlannedSessions: Int
        public let minimumAdherence: Double
        public let maximumTrendGrowth: Double

        public init(
            minimumMeasurements: Int = 6,
            minimumPlannedSessions: Int = 6,
            minimumAdherence: Double = 0.80,
            maximumTrendGrowth: Double = 0.03
        ) {
            self.minimumMeasurements = max(2, minimumMeasurements)
            self.minimumPlannedSessions = max(1, minimumPlannedSessions)
            self.minimumAdherence = min(max(minimumAdherence.isFinite ? minimumAdherence : 0.80, 0), 1)
            self.maximumTrendGrowth = max(maximumTrendGrowth.isFinite ? maximumTrendGrowth : 0.03, 0)
        }
    }

    public static func review(
        evidence: PlateauGoalEvidence,
        configuration: LongTermGoalConfiguration,
        thresholds: EvidenceThresholds = EvidenceThresholds()
    ) -> PlateauGoalReview {
        let usableValues = evidence.strengthValues.filter { $0.isFinite && $0 > 0 }
        guard usableValues.count >= thresholds.minimumMeasurements else {
            return insufficientTrend(usableValues.count, minimum: thresholds.minimumMeasurements)
        }
        let planned = max(0, evidence.plannedSessions)
        let completed = min(max(0, evidence.completedSessions), planned)
        let adherence = planned > 0 ? Double(completed) / Double(planned) : 0
        guard planned >= thresholds.minimumPlannedSessions, adherence >= thresholds.minimumAdherence else {
            return insufficientAdherence(
                completed: completed,
                planned: planned,
                minimumAdherence: thresholds.minimumAdherence
            )
        }
        guard let first = usableValues.first, let last = usableValues.last else { return noTrend() }
        let trend = (last - first) / first
        guard abs(trend) <= thresholds.maximumTrendGrowth else {
            return movingTrend(trend)
        }
        return plateauProposal(
            evidence: evidence,
            configuration: configuration,
            trend: trend
        )
    }

    private static func plateauProposal(
        evidence: PlateauGoalEvidence,
        configuration: LongTermGoalConfiguration,
        trend: Double
    ) -> PlateauGoalReview {
        let measurements = evidence.strengthValues.filter { $0.isFinite && $0 > 0 }.count
        let planned = max(0, evidence.plannedSessions)
        let completed = min(max(0, evidence.completedSessions), planned)
        let proposedTarget = configuration.targetBounds.clamp(
            configuration.activeTarget + Self.targetDirection(for: configuration.desiredPhase)
                * configuration.targetStep
        )
        let phaseText = Self.phaseLabel(configuration.desiredPhase)
        let proposal = GoalStrategyProposal(
            id: "\(evidence.historyRevision):\(configuration.desiredPhase.rawValue):\(proposedTarget)",
            sourceRevision: evidence.historyRevision,
            phase: configuration.desiredPhase,
            target: proposedTarget,
            targetUnit: configuration.targetUnit,
            evidence: "Strength estimates changed by \(Self.percent(trend)) across "
                + "\(measurements) measurements with \(completed) of \(planned) planned "
                + "sessions completed. Strength score "
                + "\(min(max(evidence.currentStrengthScore, 0), 100))/100. "
                + "Goal: \(configuration.goalName).",
            uncertainty: "This short trend is observational. Recovery, nutrition, measurement "
                + "variation, and other factors may contribute.",
            milestones: [
                GoalStrategyMilestone(
                    month: 1,
                    description: "Keep the current routine and review training and recovery."
                ),
                GoalStrategyMilestone(
                    month: 2,
                    description: "Compare strength trend and adherence with this baseline."
                ),
                GoalStrategyMilestone(
                    month: 3,
                    description: "Review progress toward the \(phaseText) goal and adjust together."
                ),
            ]
        )
        return PlateauGoalReview(
            proposal: proposal,
            explanation: "A plateau is possible; the evidence supports reviewing a bounded "
                + "\(phaseText) strategy. The active phase and target stay unchanged unless you approve."
        )
    }

    private static func insufficientTrend(_ count: Int, minimum: Int) -> PlateauGoalReview {
        PlateauGoalReview(
            proposal: nil,
            explanation: "Not enough strength trend evidence yet: \(count) of \(minimum) measurements."
        )
    }

    private static func insufficientAdherence(
        completed: Int,
        planned: Int,
        minimumAdherence: Double
    ) -> PlateauGoalReview {
        PlateauGoalReview(
            proposal: nil,
            explanation: "Adherence is \(completed) of \(planned) planned sessions; "
                + "a plateau review waits for at least "
                + "\(Int((minimumAdherence * 100).rounded()))% adherence."
        )
    }

    private static func noTrend() -> PlateauGoalReview {
        PlateauGoalReview(proposal: nil, explanation: "Strength trend evidence is unavailable.")
    }

    private static func movingTrend(_ trend: Double) -> PlateauGoalReview {
        let direction = trend > 0 ? "increased" : "decreased"
        return PlateauGoalReview(
            proposal: nil,
            explanation: "Strength estimates \(direction) by \(Self.percent(abs(trend))); "
                + "the available trend does not indicate a plateau."
        )
    }

    private static func targetDirection(for phase: GoalPhase) -> Double {
        switch phase {
        case .muscleGain: 1
        case .maintenance: 0
        case .fatLoss: -1
        }
    }

    private static func phaseLabel(_ phase: GoalPhase) -> String {
        switch phase {
        case .muscleGain: "muscle-gain"
        case .maintenance: "maintenance"
        case .fatLoss: "fat-loss"
        }
    }

    private static func percent(_ value: Double) -> String {
        "\((value * 100).formatted(.number.precision(.fractionLength(1))))%"
    }
}
