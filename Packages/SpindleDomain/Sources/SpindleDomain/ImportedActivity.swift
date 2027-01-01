public import Foundation

/// An imported activity that may provide evidence for a planned commitment.
public struct ImportedActivity: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startedAt: Date
    public let durationMinutes: Int
    public let source: DataSourceKind
    public let hasSetDetail: Bool
    public let isSpindleOwned: Bool

    public init(
        id: UUID,
        activityKind: PlannedActivityKind,
        startedAt: Date,
        durationMinutes: Int,
        source: DataSourceKind,
        hasSetDetail: Bool = false,
        isSpindleOwned: Bool = false
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startedAt = startedAt
        self.durationMinutes = max(0, durationMinutes)
        self.source = source
        self.hasSetDetail = hasSetDetail
        self.isSpindleOwned = isSpindleOwned
    }

    public var endedAt: Date {
        startedAt.addingTimeInterval(Double(durationMinutes) * 60)
    }
}
