public import Foundation

public enum CoachingTrialStatus: String, Codable, Sendable {
    case active
    case kept
    case reverted
    case stopped
}

/// A bounded, user-started experiment anchored to the observation that prompted it.
public struct CoachingTrial: Codable, Equatable, Sendable {
    public let findingID: String
    public let rationale: String
    public let change: String
    public let successMeasure: String
    public let baselineEffect: Double
    public let baselineSampleSize: Int
    public let startedAt: Date
    public let reviewDate: Date
    public var status: CoachingTrialStatus
    public var reviewSummary: String?

    public init(
        findingID: String,
        rationale: String,
        change: String,
        successMeasure: String,
        baselineEffect: Double,
        baselineSampleSize: Int,
        startedAt: Date,
        reviewDate: Date,
        status: CoachingTrialStatus = .active,
        reviewSummary: String? = nil
    ) {
        self.findingID = findingID
        self.rationale = rationale
        self.change = change
        self.successMeasure = successMeasure
        self.baselineEffect = baselineEffect
        self.baselineSampleSize = max(0, baselineSampleSize)
        self.startedAt = startedAt
        self.reviewDate = reviewDate
        self.status = status
        self.reviewSummary = reviewSummary
    }
}
