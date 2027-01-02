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

/// A link between a habit and the next day. It never claims a cause.
public struct CorrelationFinding: Identifiable, Equatable, Sendable {
    /// The same pair keeps its ID, so a dismissed one stays dismissed.
    public let id: String
    public let title: String
    /// What was compared, with both averages.
    public let detail: String
    public let daysCompared: Int
    /// The average after more of the habit, minus the average after less, in the unit of the outcome.
    public let difference: Double

    public init(id: String, title: String, detail: String, daysCompared: Int, difference: Double) {
        self.id = id
        self.title = title
        self.detail = detail
        self.daysCompared = daysCompared
        self.difference = difference
    }
}
