public import Foundation

/// An imported activity that may provide evidence for a planned commitment.
public struct ImportedActivity: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startedAt: Date
    public let durationMinutes: Int
    public let source: DataSourceKind
    public let hasSetDetail: Bool
    public let isBioCoachOwned: Bool

    public init(
        id: UUID,
        activityKind: PlannedActivityKind,
        startedAt: Date,
        durationMinutes: Int,
        source: DataSourceKind,
        hasSetDetail: Bool = false,
        isBioCoachOwned: Bool = false
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startedAt = startedAt
        self.durationMinutes = max(0, durationMinutes)
        self.source = source
        self.hasSetDetail = hasSetDetail
        self.isBioCoachOwned = isBioCoachOwned
    }

    public var endedAt: Date {
        startedAt.addingTimeInterval(Double(durationMinutes) * 60)
    }
}

/// User-visible outcome of resolving imported activity evidence against planned commitments.
public enum ActivityMatchOutcome: Codable, Equatable, Sendable {
    case matched(planID: UUID)
    case needsReview(candidatePlanIDs: [UUID], reason: ReviewReason)
    case unmatched

    public enum ReviewReason: String, Codable, Equatable, Sendable {
        case ambiguousPlan
        case liftingNeedsSetDetail
        case alreadyCredited
    }
}

/// A provenance-preserving resolution, including a user's correction when one was made.
public struct ActivityMatch: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let activityID: UUID
    public let source: DataSourceKind
    public let outcome: ActivityMatchOutcome
    public let wasCorrected: Bool

    public init(
        id: UUID,
        activityID: UUID,
        source: DataSourceKind,
        outcome: ActivityMatchOutcome,
        wasCorrected: Bool = false
    ) {
        self.id = id
        self.activityID = activityID
        self.source = source
        self.outcome = outcome
        self.wasCorrected = wasCorrected
    }

    public func corrected(to planID: UUID) -> Self {
        Self(
            id: id,
            activityID: activityID,
            source: source,
            outcome: .matched(planID: planID),
            wasCorrected: true
        )
    }
}
