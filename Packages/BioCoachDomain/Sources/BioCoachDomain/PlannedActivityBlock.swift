public import Foundation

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
    public let location: String?
    public let notes: String?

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
        customAvailabilityEndMinute: Int? = nil,
        location: String? = nil,
        notes: String? = nil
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
        self.location = location
        self.notes = notes
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }

    public var ownershipTag: String {
        "\(Self.bioCoachOwnershipPrefix)\(id.uuidString)"
    }

    public var calendarEventTitle: String {
        if let customTitle, !customTitle.isEmpty, activityKind == .gym || activityKind == .conditioning {
            return "Bio-Coach: \(customTitle)"
        }
        return switch activityKind {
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
            customAvailabilityEndMinute: customAvailabilityEndMinute,
            location: location,
            notes: notes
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
            customAvailabilityEndMinute: customAvailabilityEndMinute,
            location: location,
            notes: notes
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
            customAvailabilityEndMinute: customAvailabilityEndMinute,
            location: location,
            notes: notes
        )
    }
}
