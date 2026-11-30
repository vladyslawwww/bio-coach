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

/// Persisted user settings and history for water and supplement routines.
public struct WellnessRoutineSnapshot: Codable, Equatable, Sendable {
    public let waterRoutine: WaterRoutine?
    public let activeSupplementSchedule: SupplementSchedule?
    public let pendingProposal: SupplementChangeProposal?
    public let waterLogs: [WaterIntakeLog]
    public let supplementLogs: [SupplementIntakeLog]

    public init(
        waterRoutine: WaterRoutine? = nil,
        activeSupplementSchedule: SupplementSchedule? = nil,
        pendingProposal: SupplementChangeProposal? = nil,
        waterLogs: [WaterIntakeLog] = [],
        supplementLogs: [SupplementIntakeLog] = []
    ) {
        self.waterRoutine = waterRoutine
        self.activeSupplementSchedule = activeSupplementSchedule
        self.pendingProposal = pendingProposal
        self.waterLogs = waterLogs
        self.supplementLogs = supplementLogs
    }
}
