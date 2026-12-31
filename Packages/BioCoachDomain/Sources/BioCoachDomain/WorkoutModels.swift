public import Foundation

/// Origin of a synchronized health or workout record for deterministic deduplication.
public enum DataSourceKind: String, Codable, Sendable, CaseIterable {
    case appleHealth
    case appleWatch
    case fitatuViaHealthKit
    case fitatuImport
    case manualEntry
}

/// A gym or home workout session, including ADHD-friendly Minimum Viable Sessions.
public struct WorkoutSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let durationMinutes: Int
    public let recordedEndAt: Date?
    public let sessionRPE: Int?
    public let sessionNotes: String?
    public let sets: [ExerciseSetLog]
    /// True when the user showed up for a short low-friction session to preserve momentum.
    public let isMinimumViableSession: Bool
    /// True when the workout took place at the gym and counts toward monthly gym ROI.
    public let isGymVisit: Bool
    /// Configured venue used for this visit, when captured.
    public let venueID: String?
    /// Memberships the user confirmed were eligible for this completed visit.
    public let confirmedEligibleMembershipIDs: [String]
    /// True when the user deliberately shortened the active session to fit available time.
    public let isShortened: Bool
    public let source: DataSourceKind

    private enum CodingKeys: String, CodingKey {
        case id
        case startedAt
        case durationMinutes, recordedEndAt, sessionRPE, sessionNotes
        case sets
        case isMinimumViableSession
        case isGymVisit
        case venueID
        case confirmedEligibleMembershipIDs
        case isShortened
        case source
    }

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        durationMinutes: Int,
        sets: [ExerciseSetLog],
        isMinimumViableSession: Bool = false,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        confirmedEligibleMembershipIDs: [String] = [],
        isShortened: Bool = false,
        source: DataSourceKind = .manualEntry,
        recordedEndAt: Date? = nil,
        sessionRPE: Int? = nil,
        sessionNotes: String? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.durationMinutes = max(1, durationMinutes)
        self.recordedEndAt = recordedEndAt
        self.sessionRPE = sessionRPE
        self.sessionNotes = sessionNotes
        self.sets = sets
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        self.venueID = venueID
        self.confirmedEligibleMembershipIDs = confirmedEligibleMembershipIDs
        self.isShortened = isShortened
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        durationMinutes = try max(1, container.decode(Int.self, forKey: .durationMinutes))
        recordedEndAt = try container.decodeIfPresent(Date.self, forKey: .recordedEndAt)
        sessionRPE = try container.decodeIfPresent(Int.self, forKey: .sessionRPE)
        sessionNotes = try container.decodeIfPresent(String.self, forKey: .sessionNotes)
        sets = try container.decode([ExerciseSetLog].self, forKey: .sets)
        isMinimumViableSession = try container.decode(Bool.self, forKey: .isMinimumViableSession)
        isGymVisit = try container.decodeIfPresent(Bool.self, forKey: .isGymVisit) ?? true
        venueID = try container.decodeIfPresent(String.self, forKey: .venueID)
        confirmedEligibleMembershipIDs = try container.decodeIfPresent(
            [String].self,
            forKey: .confirmedEligibleMembershipIDs
        ) ?? []
        isShortened = try container.decodeIfPresent(Bool.self, forKey: .isShortened) ?? false
        source = try container.decode(DataSourceKind.self, forKey: .source)
    }

    public var endedAt: Date {
        recordedEndAt ?? startedAt.addingTimeInterval(Double(durationMinutes) * 60)
    }

    public func replacingMetadata(
        start: Date, end: Date?, rpe: Int?, notes: String?
    ) throws -> Self {
        guard
            end.map({ $0 > start && $0.timeIntervalSince(start) <= 86400 }) != false,
            rpe.map({ (0 ... 10).contains($0) }) != false
        else { throw DomainValidationError.invalidCoachHealthRecord }
        return Self(
            id: id,
            startedAt: start,
            durationMinutes: end.map { Int($0.timeIntervalSince(start) / 60) } ?? durationMinutes,
            sets: sets,
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: isGymVisit,
            venueID: venueID,
            confirmedEligibleMembershipIDs: confirmedEligibleMembershipIDs,
            isShortened: isShortened,
            source: source,
            recordedEndAt: end,
            sessionRPE: rpe,
            sessionNotes: notes
        )
    }

    public var averageStimulusQuality: Double {
        guard !sets.isEmpty else {
            return 0
        }
        let total = sets.reduce(0.0) { $0 + $1.stimulusQuality }
        return total / Double(sets.count)
    }

    /// Strict chronological ordering with deterministic UUID tie-break for equal start times.
    public static func chronologicalOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        (lhs.startedAt, lhs.id.uuidString) < (rhs.startedAt, rhs.id.uuidString)
    }
}
