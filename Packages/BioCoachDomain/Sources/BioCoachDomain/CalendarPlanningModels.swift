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
    case walk
    case minimumViableSession
}

/// A scheduled block of activity placed into a calendar day.
public struct PlannedActivityBlock: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startDate: Date
    public let endDate: Date
    public let calendarEventId: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        activityKind: PlannedActivityKind,
        startDate: Date,
        endDate: Date,
        calendarEventId: String? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }
}
