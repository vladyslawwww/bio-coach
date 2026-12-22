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
