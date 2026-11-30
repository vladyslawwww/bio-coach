public import Foundation

/// A water bottle amount the user chooses for quick logging.
public struct WaterRoutine: Codable, Equatable, Sendable {
    public let bottleAmountMillilitres: Int
    public let cue: RoutineCue?

    public init(bottleAmountMillilitres: Int, cue: RoutineCue? = nil) throws {
        guard bottleAmountMillilitres > 0 else {
            throw DomainValidationError.nonPositiveAmount(bottleAmountMillilitres)
        }
        self.bottleAmountMillilitres = bottleAmountMillilitres
        self.cue = cue
    }
}

/// A cue scheduled relative to a routine anchor, such as a user-defined morning routine.
public struct RoutineCue: Codable, Equatable, Sendable {
    public let anchorID: String
    public let anchorTime: Date
    public let offsetMinutes: Int

    public init(anchorID: String, anchorTime: Date, offsetMinutes: Int) throws {
        let normalizedID = anchorID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty else { throw DomainValidationError.emptyRoutineAnchorID }
        self.anchorID = normalizedID
        self.anchorTime = anchorTime
        self.offsetMinutes = offsetMinutes
    }

    public var scheduledTime: Date {
        anchorTime.addingTimeInterval(TimeInterval(offsetMinutes * 60))
    }

    public func movingAnchor(to time: Date) throws -> Self {
        try Self(anchorID: anchorID, anchorTime: time, offsetMinutes: offsetMinutes)
    }
}

/// A user-configured supplement schedule; this records a routine and does not recommend dosing.
public struct SupplementSchedule: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let amount: String
    public let unit: String
    /// Local wall-clock minute from midnight, in `0..<1440`.
    public let scheduledMinuteOfDay: Int
    public let cue: RoutineCue?

    public init(
        id: UUID = UUID(),
        name: String,
        amount: String,
        unit: String,
        scheduledMinuteOfDay: Int,
        cue: RoutineCue? = nil
    ) throws {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else { throw DomainValidationError.emptySupplementName }
        guard !normalizedAmount.isEmpty, !normalizedUnit.isEmpty else {
            throw DomainValidationError.emptySupplementAmount
        }
        guard (0 ..< 1440).contains(scheduledMinuteOfDay) else {
            throw DomainValidationError.invalidScheduledMinute(scheduledMinuteOfDay)
        }
        self.id = id
        self.name = normalizedName
        self.amount = normalizedAmount
        self.unit = normalizedUnit
        self.scheduledMinuteOfDay = scheduledMinuteOfDay
        self.cue = cue
    }
}

public enum WaterLogEntryKind: String, Codable, Equatable, Sendable {
    case configuredBottle
    case customAmount
}

/// An immutable water log with amount, time, and source provenance.
public struct WaterIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let amountMillilitres: Int
    public let loggedAt: Date
    public let source: DataSourceKind
    public let entryKind: WaterLogEntryKind

    public init(
        id: UUID = UUID(),
        amountMillilitres: Int,
        loggedAt: Date,
        source: DataSourceKind = .manualEntry,
        entryKind: WaterLogEntryKind
    ) throws {
        guard amountMillilitres > 0 else {
            throw DomainValidationError.nonPositiveAmount(amountMillilitres)
        }
        self.id = id
        self.amountMillilitres = amountMillilitres
        self.loggedAt = loggedAt
        self.source = source
        self.entryKind = entryKind
    }
}

/// A completed entry from the user's scheduled supplement routine, preserving what was logged.
public struct SupplementIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let scheduleID: UUID
    public let scheduleName: String
    public let amount: String
    public let unit: String
    public let loggedAt: Date
    public let source: DataSourceKind

    public init(
        id: UUID = UUID(),
        scheduleID: UUID,
        scheduleName: String,
        amount: String,
        unit: String,
        loggedAt: Date,
        source: DataSourceKind = .manualEntry
    ) throws {
        let name = scheduleName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DomainValidationError.emptySupplementName }
        guard !normalizedAmount.isEmpty, !normalizedUnit.isEmpty else {
            throw DomainValidationError.emptySupplementAmount
        }
        self.id = id
        self.scheduleID = scheduleID
        self.scheduleName = name
        self.amount = normalizedAmount
        self.unit = normalizedUnit
        self.loggedAt = loggedAt
        self.source = source
    }
}

/// A user-reviewed proposal. It becomes active only after explicit approval.
public struct SupplementChangeProposal: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let currentScheduleID: UUID?
    public let proposedSchedule: SupplementSchedule
    public let reason: String
    public let evidence: String
    public let uncertainty: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        currentScheduleID: UUID?,
        proposedSchedule: SupplementSchedule,
        reason: String,
        evidence: String,
        uncertainty: String,
        createdAt: Date
    ) throws {
        let normalizedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedEvidence = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUncertainty = uncertainty.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedReason.isEmpty, !normalizedEvidence.isEmpty, !normalizedUncertainty.isEmpty else {
            throw DomainValidationError.incompleteSupplementProposal
        }
        self.id = id
        self.currentScheduleID = currentScheduleID
        self.proposedSchedule = proposedSchedule
        self.reason = normalizedReason
        self.evidence = normalizedEvidence
        self.uncertainty = normalizedUncertainty
        self.createdAt = createdAt
    }
}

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

/// A durable Coach message receipt keeps local retry and undo identities together.
public struct WellnessCoachMessageReceipt: Codable, Equatable, Sendable {
    public let messageID: UUID
    public let waterLogIDs: [UUID]
    public let supplementLogIDs: [UUID]

    public init(messageID: UUID, waterLogIDs: [UUID], supplementLogIDs: [UUID]) {
        self.messageID = messageID
        self.waterLogIDs = waterLogIDs
        self.supplementLogIDs = supplementLogIDs
    }
}

/// Persisted user settings and history for water and supplement routines.
public struct WellnessRoutineSnapshot: Codable, Equatable, Sendable {
    public let waterRoutine: WaterRoutine?
    public let activeSupplementSchedule: SupplementSchedule?
    public let pendingProposal: SupplementChangeProposal?
    public let waterLogs: [WaterIntakeLog]
    public let supplementLogs: [SupplementIntakeLog]
    public let pendingPauseProposal: RoutinePauseProposal?
    public let routinePause: RoutinePause?
    /// Durable chat receipts prevent replaying local intake commands and retain their undo links.
    public let coachMessageReceipts: [WellnessCoachMessageReceipt]?

    public init(
        waterRoutine: WaterRoutine? = nil,
        activeSupplementSchedule: SupplementSchedule? = nil,
        pendingProposal: SupplementChangeProposal? = nil,
        waterLogs: [WaterIntakeLog] = [],
        supplementLogs: [SupplementIntakeLog] = [],
        pendingPauseProposal: RoutinePauseProposal? = nil,
        routinePause: RoutinePause? = nil,
        coachMessageReceipts: [WellnessCoachMessageReceipt]? = nil
    ) {
        self.waterRoutine = waterRoutine
        self.activeSupplementSchedule = activeSupplementSchedule
        self.pendingProposal = pendingProposal
        self.waterLogs = waterLogs
        self.supplementLogs = supplementLogs
        self.pendingPauseProposal = pendingPauseProposal
        self.routinePause = routinePause
        self.coachMessageReceipts = coachMessageReceipts
    }
}
