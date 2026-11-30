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

    public init(
        id: String,
        calendarId: String,
        title: String = "Busy",
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.isAllDay = isAllDay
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

/// A scheduled block of activity placed into a calendar day.
public struct PlannedActivityBlock: Identifiable, Codable, Equatable, Sendable {
    public static let bioCoachOwnershipPrefix = "Bio-Coach-Plan:"

    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startDate: Date
    public let endDate: Date
    public let calendarEventId: String?
    public let targetCalendarId: String?
    public let reservationKey: String?
    public let createdAt: Date
    public let customCommitmentID: UUID?
    public let customTitle: String?
    public let customCriteria: String?
    public let customAvailabilityStartMinute: Int?
    public let customAvailabilityEndMinute: Int?

    public init(
        id: UUID = UUID(),
        activityKind: PlannedActivityKind,
        startDate: Date,
        endDate: Date,
        calendarEventId: String? = nil,
        targetCalendarId: String? = nil,
        reservationKey: String? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0),
        customCommitmentID: UUID? = nil,
        customTitle: String? = nil,
        customCriteria: String? = nil,
        customAvailabilityStartMinute: Int? = nil,
        customAvailabilityEndMinute: Int? = nil
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.calendarEventId = calendarEventId
        self.targetCalendarId = targetCalendarId
        self.reservationKey = reservationKey
        self.createdAt = createdAt
        self.customCommitmentID = customCommitmentID
        self.customTitle = customTitle
        self.customCriteria = customCriteria
        self.customAvailabilityStartMinute = customAvailabilityStartMinute
        self.customAvailabilityEndMinute = customAvailabilityEndMinute
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }

    public var ownershipTag: String {
        "\(Self.bioCoachOwnershipPrefix)\(id.uuidString)"
    }

    public var calendarEventTitle: String {
        switch activityKind {
        case .gym: "Bio-Coach: Gym Session"
        case .conditioning: "Bio-Coach: Conditioning"
        case .walk: "Bio-Coach: NEAT Walk"
        case .standingBreak: "Bio-Coach: Standing Break"
        case .minimumViableSession: "Bio-Coach: 15-min MVS"
        case .custom: "Bio-Coach: \(customTitle ?? "Custom commitment")"
        }
    }

    public func convertedToMVS() -> Self {
        Self(
            id: id,
            activityKind: .minimumViableSession,
            startDate: startDate,
            endDate: startDate.addingTimeInterval(900),
            calendarEventId: calendarEventId,
            targetCalendarId: targetCalendarId,
            reservationKey: reservationKey,
            createdAt: createdAt,
            customCommitmentID: customCommitmentID,
            customTitle: customTitle,
            customCriteria: customCriteria,
            customAvailabilityStartMinute: customAvailabilityStartMinute,
            customAvailabilityEndMinute: customAvailabilityEndMinute
        )
    }

    public func rescheduled(by offset: TimeInterval) -> Self {
        Self(
            id: id,
            activityKind: activityKind,
            startDate: startDate.addingTimeInterval(offset),
            endDate: endDate.addingTimeInterval(offset),
            calendarEventId: calendarEventId,
            targetCalendarId: targetCalendarId,
            reservationKey: reservationKey,
            createdAt: createdAt,
            customCommitmentID: customCommitmentID,
            customTitle: customTitle,
            customCriteria: customCriteria,
            customAvailabilityStartMinute: customAvailabilityStartMinute,
            customAvailabilityEndMinute: customAvailabilityEndMinute
        )
    }

    public func withCalendarLink(eventId: String?, calendarId: String?) -> Self {
        Self(
            id: id,
            activityKind: activityKind,
            startDate: startDate,
            endDate: endDate,
            calendarEventId: eventId,
            targetCalendarId: calendarId,
            reservationKey: reservationKey,
            createdAt: createdAt,
            customCommitmentID: customCommitmentID,
            customTitle: customTitle,
            customCriteria: customCriteria,
            customAvailabilityStartMinute: customAvailabilityStartMinute,
            customAvailabilityEndMinute: customAvailabilityEndMinute
        )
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
