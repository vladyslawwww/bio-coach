public import Foundation

public extension GymMembershipROI {
    /// Counts completed sessions inside a period and derives cost per visit.
    static func from(
        sessions: [WorkoutSession],
        monthlyFee: Double,
        currencyCode: String,
        period: DateInterval
    ) -> GymMembershipROI {
        let visits = sessions.count(where: { period.contains($0.startedAt) })
        return GymMembershipROI(
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            visitsInPeriod: visits
        )
    }
}
