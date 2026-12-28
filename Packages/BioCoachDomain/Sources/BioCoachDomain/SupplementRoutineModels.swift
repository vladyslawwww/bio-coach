public import Foundation

/// A user-configured supplement schedule; this records a routine and does not recommend dosing.
public struct SupplementSchedule: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let amount: String
    public let unit: String
    /// Local wall-clock minute from midnight, in `0..<1440`.
    public let scheduledMinuteOfDay: Int
    public let timingSlot: SupplementTimingSlot
    public let notes: String?
    public let cue: RoutineCue?

    private enum CodingKeys: String, CodingKey {
        case id, name, amount, unit, scheduledMinuteOfDay, timingSlot, notes, cue
    }

    public init(
        id: UUID = UUID(),
        name: String,
        amount: String,
        unit: String,
        scheduledMinuteOfDay: Int,
        timingSlot: SupplementTimingSlot? = nil,
        notes: String? = nil,
        cue: RoutineCue? = nil
    ) throws {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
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
        self.timingSlot = timingSlot ?? SupplementTimingSlot.inferred(fromMinute: scheduledMinuteOfDay)
        self.notes = trimmedNotes?.isEmpty == true ? nil : trimmedNotes
        self.cue = cue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let name = try container.decode(String.self, forKey: .name)
        let amount = try container.decode(String.self, forKey: .amount)
        let unit = try container.decode(String.self, forKey: .unit)
        let minute = try container.decode(Int.self, forKey: .scheduledMinuteOfDay)
        let slot = try container.decodeIfPresent(SupplementTimingSlot.self, forKey: .timingSlot)
        let notes = try container.decodeIfPresent(String.self, forKey: .notes)
        let cue = try container.decodeIfPresent(RoutineCue.self, forKey: .cue)
        try self.init(
            id: id,
            name: name,
            amount: amount,
            unit: unit,
            scheduledMinuteOfDay: minute,
            timingSlot: slot,
            notes: notes,
            cue: cue
        )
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
    /// Local log identifiers used to derive this proposal.
    public let evidenceLogIDs: [UUID]
    public let uncertainty: String
    public let createdAt: Date

    public var evidenceKey: String {
        guard !evidenceLogIDs.isEmpty else { return id.uuidString }
        return evidenceLogIDs.map(\.uuidString).sorted().joined(separator: ":")
    }

    public init(
        id: UUID = UUID(),
        currentScheduleID: UUID?,
        proposedSchedule: SupplementSchedule,
        reason: String,
        evidence: String,
        evidenceLogIDs: [UUID] = [],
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
        self.evidenceLogIDs = evidenceLogIDs
        self.uncertainty = normalizedUncertainty
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, currentScheduleID, proposedSchedule, reason, evidence, evidenceLogIDs, uncertainty, createdAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        currentScheduleID = try container.decodeIfPresent(UUID.self, forKey: .currentScheduleID)
        proposedSchedule = try container.decode(SupplementSchedule.self, forKey: .proposedSchedule)
        reason = try container.decode(String.self, forKey: .reason)
        evidence = try container.decode(String.self, forKey: .evidence)
        evidenceLogIDs = try container.decodeIfPresent([UUID].self, forKey: .evidenceLogIDs) ?? []
        uncertainty = try container.decode(String.self, forKey: .uncertainty)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(currentScheduleID, forKey: .currentScheduleID)
        try container.encode(proposedSchedule, forKey: .proposedSchedule)
        try container.encode(reason, forKey: .reason)
        try container.encode(evidence, forKey: .evidence)
        try container.encode(evidenceLogIDs, forKey: .evidenceLogIDs)
        try container.encode(uncertainty, forKey: .uncertainty)
        try container.encode(createdAt, forKey: .createdAt)
    }
}
