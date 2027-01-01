public import Foundation

/// A calendar-derived suggestion that never changes a routine until the user confirms it.
public struct RoutinePauseProposal: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startDate: Date
    public let endDate: Date
    public let reason: String
    public let calendarEventIDs: [String]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        startDate: Date,
        endDate: Date,
        reason: String,
        calendarEventIDs: [String],
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) throws {
        let normalizedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard startDate < endDate else { throw DomainValidationError.invalidRoutinePauseRange }
        guard !normalizedReason.isEmpty else { throw DomainValidationError.incompleteRoutinePauseProposal }
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.reason = normalizedReason
        self.calendarEventIDs = Array(Set(calendarEventIDs)).sorted()
        self.createdAt = createdAt
    }

    public func confirming() -> RoutinePause {
        RoutinePause(id: id, startDate: startDate, endDate: endDate, endedAt: nil)
    }
}

/// A user-confirmed pause that keeps existing routine settings and history intact.
public struct RoutinePause: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startDate: Date
    public let endDate: Date
    public let endedAt: Date?

    public init(id: UUID, startDate: Date, endDate: Date, endedAt: Date?) {
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.endedAt = endedAt
    }

    public func isActive(at date: Date) -> Bool {
        date >= startDate && date < min(endDate, endedAt ?? endDate)
    }

    public func ending(at date: Date) -> Self {
        Self(id: id, startDate: startDate, endDate: endDate, endedAt: min(date, endDate))
    }
}

/// Finds explicit travel or holiday calendar events and returns a reviewable proposal.
public enum RoutinePauseProposalDetector {
    public static func proposal(
        from windows: [CalendarBusyWindow],
        createdAt: Date
    ) throws -> RoutinePauseProposal? {
        let keywords = ["holiday", "vacation", "travel", "trip", "away"]
        let candidates = windows.filter { window in
            let title = window.title.localizedLowercase
            let isLongEvent = window.isAllDay || window.durationMinutes >= 12 * 60
            return window.endDate > createdAt && isLongEvent && keywords.contains(where: title.contains)
        }
        guard
            let firstEvent = candidates.map(\.startDate).min(),
            let last = candidates.map(\.endDate).max()
        else {
            return nil
        }
        let first = max(createdAt, firstEvent)
        guard first < last else { return nil }
        return try RoutinePauseProposal(
            startDate: first,
            endDate: last,
            reason: "Your calendar shows a possible holiday or trip.",
            calendarEventIDs: candidates.map(\.id),
            createdAt: createdAt
        )
    }
}
