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

/// Five motivating Bio-Coach pillar scores (0...100).
public struct CoachPillarScores: Codable, Equatable, Sendable {
    public let physique: Int
    public let longevity: Int
    public let strength: Int
    public let consistency: Int
    public let readiness: Int

    public init(physique: Int, longevity: Int, strength: Int, consistency: Int, readiness: Int) {
        self.physique = Self.clamp(physique)
        self.longevity = Self.clamp(longevity)
        self.strength = Self.clamp(strength)
        self.consistency = Self.clamp(consistency)
        self.readiness = Self.clamp(readiness)
    }

    public var overall: Int {
        Int(
            (Double(physique) * 0.22
                + Double(longevity) * 0.22
                + Double(strength) * 0.22
                + Double(consistency) * 0.20
                + Double(readiness) * 0.14).rounded()
        )
    }

    private static func clamp(_ value: Int) -> Int {
        min(max(value, 0), 100)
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
