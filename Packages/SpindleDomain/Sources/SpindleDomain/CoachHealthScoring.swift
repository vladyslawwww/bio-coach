/// Gym membership financial return on investment.
public struct GymMembershipROI: Codable, Equatable, Sendable {
    public let monthlyFee: Double
    public let currencyCode: String
    public let visitsInPeriod: Int

    public init(monthlyFee: Double, currencyCode: String, visitsInPeriod: Int) {
        self.monthlyFee = max(0, monthlyFee)
        self.currencyCode = currencyCode
        self.visitsInPeriod = max(0, visitsInPeriod)
    }

    public var costPerVisit: Double? {
        guard visitsInPeriod > 0 else {
            return nil
        }
        return monthlyFee / Double(visitsInPeriod)
    }
}

/// Deterministic correlation or lagged behavioral finding surfaced to the user and AI coach.
public struct CorrelationFinding: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let triggerSummary: String
    public let outcomeSummary: String
    /// Relative probability or metric delta (e.g. +0.42 = +42 percentage points higher skip rate).
    public let effectDelta: Double
    public let sampleSize: Int
    public let actionableNudge: String

    public init(
        id: String,
        triggerSummary: String,
        outcomeSummary: String,
        effectDelta: Double,
        sampleSize: Int,
        actionableNudge: String
    ) {
        self.id = id
        self.triggerSummary = triggerSummary
        self.outcomeSummary = outcomeSummary
        self.effectDelta = effectDelta
        self.sampleSize = sampleSize
        self.actionableNudge = actionableNudge
    }
}
