public import Foundation

/// A scheduled block of activity placed into a calendar day.
public struct PlannedActivityBlock: Identifiable, Codable, Equatable, Sendable {
    public static let spindleOwnershipPrefix = "Spindle-Plan:"

    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startDate: Date
    public let endDate: Date
    public let calendarEventId: String?
    public let targetCalendarId: String?
    public let createdAt: Date
    public let customTitle: String?
    public let location: String?
    public let notes: String?

    public init(
        id: UUID = UUID(),
        activityKind: PlannedActivityKind,
        startDate: Date,
        endDate: Date,
        calendarEventId: String? = nil,
        targetCalendarId: String? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0),
        customTitle: String? = nil,
        location: String? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.calendarEventId = calendarEventId
        self.targetCalendarId = targetCalendarId
        self.createdAt = createdAt
        self.customTitle = customTitle
        self.location = location
        self.notes = notes
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }

    public var ownershipTag: String {
        "\(Self.spindleOwnershipPrefix)\(id.uuidString)"
    }

    public var calendarEventTitle: String {
        if let customTitle, !customTitle.isEmpty, activityKind == .gym || activityKind == .conditioning {
            return "Spindle: \(customTitle)"
        }
        return switch activityKind {
        case .gym: "Spindle: Gym Session"
        case .conditioning: "Spindle: Conditioning"
        case .walk: "Spindle: NEAT Walk"
        case .standingBreak: "Spindle: Standing Break"
        }
    }

    public func scheduled(from start: Date, to end: Date) -> Self {
        Self(
            id: id,
            activityKind: activityKind,
            startDate: start,
            endDate: end,
            calendarEventId: calendarEventId,
            targetCalendarId: targetCalendarId,
            createdAt: createdAt,
            customTitle: customTitle,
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
            createdAt: createdAt,
            customTitle: customTitle,
            location: location,
            notes: notes
        )
    }
}
