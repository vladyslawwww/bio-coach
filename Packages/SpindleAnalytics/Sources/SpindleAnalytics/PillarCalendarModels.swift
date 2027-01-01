public import Foundation
public import SpindleDomain

/// Daily completion status for a Spindle pillar goal.
public enum PillarGoalStatus: String, Codable, Equatable, Sendable {
    case met
    case partial
    case open
    case protected

    public var isMetOrProtected: Bool {
        self == .met || self == .protected
    }

    public var label: String {
        switch self {
        case .met: "Met"
        case .partial: "Partial"
        case .protected: "Protected"
        case .open: "Open"
        }
    }
}

/// One thing that fills a pillar, such as protein or steps.
public struct PillarPart: Equatable, Identifiable, Sendable {
    public let title: String
    public let reading: String
    /// From 0 to 1, where 1 means done.
    public let progress: Double
    /// What would move it on. `nil` when nothing can, such as calories that are already over.
    public let next: NextAction?

    public var id: String {
        title
    }

    public var isMet: Bool {
        progress >= 1
    }

    public init(title: String, reading: String, progress: Double, next: NextAction? = nil) {
        self.title = title
        self.reading = reading
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        self.next = next
    }
}

/// Goal vs actual breakdown for a single pillar on a specific calendar day.
public struct PillarDayDetail: Equatable, Identifiable, Sendable {
    public let id: String
    public let pillar: PillarKind
    public let status: PillarGoalStatus
    public let goalSummary: String
    public let actualSummary: String
    public let progress: Double
    /// Empty when nothing is known about this day.
    public let parts: [PillarPart]

    public init(
        pillar: PillarKind,
        status: PillarGoalStatus,
        goalSummary: String,
        actualSummary: String,
        progress: Double,
        parts: [PillarPart] = []
    ) {
        id = pillar.rawValue
        self.pillar = pillar
        self.status = status
        self.goalSummary = goalSummary
        self.actualSummary = actualSummary
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        self.parts = parts
    }
}

/// All five pillars for one calendar day.
public struct PillarCalendarDay: Equatable, Identifiable, Sendable {
    public let id: String
    public let date: Date
    public let isToday: Bool
    public let isFuture: Bool
    public let pillars: [PillarDayDetail]

    public init(
        id: String,
        date: Date,
        isToday: Bool,
        isFuture: Bool,
        pillars: [PillarDayDetail]
    ) {
        self.id = id
        self.date = date
        self.isToday = isToday
        self.isFuture = isFuture
        self.pillars = pillars
    }

    public var metCount: Int {
        pillars.count { $0.status == .met }
    }

    public var protectedCount: Int {
        pillars.count { $0.status == .protected }
    }

    /// How full each pillar looks on the day screen. One with nothing to go by is left out.
    public var shownProgress: [PillarKind: Double] {
        pillars.reduce(into: [:]) { result, detail in
            guard !detail.parts.isEmpty else { return }
            result[detail.pillar] = detail.status.isMetOrProtected ? 1 : detail.progress
        }
    }

    public func detail(for pillar: PillarKind) -> PillarDayDetail? {
        pillars.first { $0.pillar == pillar }
    }
}

/// Aggregated pillar goal calendar for a single calendar month.
public struct PillarCalendarMonth: Equatable, Sendable {
    public let monthStart: Date
    public let days: [PillarCalendarDay]
    public let pillarMetCounts: [PillarKind: Int]
    public let fullSweepDays: Int

    public init(
        monthStart: Date,
        days: [PillarCalendarDay],
        pillarMetCounts: [PillarKind: Int],
        fullSweepDays: Int
    ) {
        self.monthStart = monthStart
        self.days = days
        self.pillarMetCounts = pillarMetCounts
        self.fullSweepDays = fullSweepDays
    }
}
