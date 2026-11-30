public import Foundation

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
