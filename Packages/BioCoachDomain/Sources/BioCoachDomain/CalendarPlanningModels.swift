public import Foundation

/// Metadata identifying an external calendar source.
public struct CalendarSourceInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let accountName: String?
    public let colorHex: String?
    public let allowsContentModifications: Bool

    public init(
        id: String,
        title: String,
        accountName: String? = nil,
        colorHex: String? = nil,
        allowsContentModifications: Bool = true
    ) {
        self.id = id
        self.title = title
        self.accountName = accountName
        self.colorHex = colorHex
        self.allowsContentModifications = allowsContentModifications
    }
}

/// A busy time interval from an external calendar.
public struct CalendarBusyWindow: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let calendarId: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let calendarName: String?

    public init(
        id: String,
        calendarId: String,
        title: String = "Busy",
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String? = nil
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.isAllDay = isAllDay
        self.calendarName = calendarName
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }
}

/// Category of planned activity for calendar scheduling.
public enum PlannedActivityKind: String, Codable, Equatable, Sendable, CaseIterable {
    case gym
    case conditioning
    case walk
    case standingBreak
    case minimumViableSession
    case custom
}

public extension [ActivityPlanChange] {
    /// Original revisions that have not been undone.
    var changesStillInEffect: [ActivityPlanChange] {
        let reversedIDs = Set(compactMap(\.undoesChangeID))
        return filter { $0.undoesChangeID == nil && !reversedIDs.contains($0.id) }
    }
}

/// A durable, explainable plan revision that leaves any recorded workout outcome untouched.
public struct ActivityPlanChange: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let planID: UUID
    public let before: PlannedActivityBlock
    public let after: PlannedActivityBlock?
    public let reason: String
    public let changedAt: Date
    public let undoesChangeID: UUID?

    public init(
        id: UUID = UUID(),
        planID: UUID,
        before: PlannedActivityBlock,
        after: PlannedActivityBlock?,
        reason: String,
        changedAt: Date,
        undoesChangeID: UUID? = nil
    ) {
        self.id = id
        self.planID = planID
        self.before = before
        self.after = after
        self.reason = reason
        self.changedAt = changedAt
        self.undoesChangeID = undoesChangeID
    }

    public var canUndo: Bool {
        undoesChangeID == nil
    }
}
