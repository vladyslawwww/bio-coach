public import BioCoachDomain
public import Foundation

/// Daily completion status for a Bio-Coach pillar goal.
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

/// Goal vs actual breakdown for a single pillar on a specific calendar day.
public struct PillarDayDetail: Equatable, Identifiable, Sendable {
    public let id: String
    public let pillar: PillarKind
    public let status: PillarGoalStatus
    public let goalSummary: String
    public let actualSummary: String
    public let progress: Double

    public init(
        pillar: PillarKind,
        status: PillarGoalStatus,
        goalSummary: String,
        actualSummary: String,
        progress: Double
    ) {
        id = pillar.rawValue
        self.pillar = pillar
        self.status = status
        self.goalSummary = goalSummary
        self.actualSummary = actualSummary
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
    }
}

/// Complete 5-pillar and habit summary for one calendar day.
public struct PillarCalendarDay: Equatable, Identifiable, Sendable {
    public let id: String
    public let date: Date
    public let isToday: Bool
    public let isFuture: Bool
    public let pillars: [PillarDayDetail]
    public let habitHits: [String: Bool]

    public init(
        id: String,
        date: Date,
        isToday: Bool,
        isFuture: Bool,
        pillars: [PillarDayDetail],
        habitHits: [String: Bool]
    ) {
        self.id = id
        self.date = date
        self.isToday = isToday
        self.isFuture = isFuture
        self.pillars = pillars
        self.habitHits = habitHits
    }

    public var metCount: Int {
        pillars.count { $0.status == .met }
    }

    public var partialCount: Int {
        pillars.count { $0.status == .partial }
    }

    public var protectedCount: Int {
        pillars.count { $0.status == .protected }
    }

    public var openCount: Int {
        pillars.count { $0.status == .open }
    }

    public var overallStatus: PillarGoalStatus {
        guard !isFuture else { return .open }
        if metCount + protectedCount == pillars.count, metCount > 0 {
            return .met
        }
        if protectedCount == pillars.count {
            return .protected
        }
        if metCount > 0 || partialCount > 0 {
            return .partial
        }
        return protectedCount > 0 ? .protected : .open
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
