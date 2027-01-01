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
    public let productLabel: SupplementProductLabel?

    private enum CodingKeys: String, CodingKey {
        case id, name, amount, unit, scheduledMinuteOfDay, timingSlot, notes, productLabel
    }

    public init(
        id: UUID = UUID(),
        name: String,
        amount: String,
        unit: String,
        scheduledMinuteOfDay: Int,
        timingSlot: SupplementTimingSlot? = nil,
        notes: String? = nil,
        productLabel: SupplementProductLabel? = nil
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
        self.productLabel = productLabel
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let name = try container.decode(String.self, forKey: .name)
        let amount = try container.decode(String.self, forKey: .amount)
        let unit = try container.decode(String.self, forKey: .unit)
        let minute = try container.decode(Int.self, forKey: .scheduledMinuteOfDay)
        let slot = try container.decode(SupplementTimingSlot.self, forKey: .timingSlot)
        let notes = try container.decodeIfPresent(String.self, forKey: .notes)
        try self.init(
            id: id,
            name: name,
            amount: amount,
            unit: unit,
            scheduledMinuteOfDay: minute,
            timingSlot: slot,
            notes: notes,
            productLabel: container.decodeIfPresent(SupplementProductLabel.self, forKey: .productLabel)
        )
    }

    /// Slot, then time, then name.
    static func dayOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.timingSlot != rhs.timingSlot {
            return lhs.timingSlot.sortOrder < rhs.timingSlot.sortOrder
        }
        if lhs.scheduledMinuteOfDay != rhs.scheduledMinuteOfDay {
            return lhs.scheduledMinuteOfDay < rhs.scheduledMinuteOfDay
        }
        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}
