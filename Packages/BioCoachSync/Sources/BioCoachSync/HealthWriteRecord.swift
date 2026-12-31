public import BioCoachDomain
public import Foundation

/// A Bio-Coach-owned record that has a corresponding Apple Health representation.
public struct HealthWriteRecord: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable, CaseIterable {
        case strength, walking, running, cycling, swimming, rowing, flexibility, conditioning
        case weight, bodyFat, height, waist, water, caffeine

        public var isWorkout: Bool {
            switch self {
            case .strength, .walking, .running, .cycling, .swimming, .rowing, .flexibility, .conditioning:
                true
            default: false
            }
        }
    }

    public let id: UUID
    public let kind: Kind
    public let start: Date
    public let end: Date
    public let value: Double?

    public init(id: UUID, kind: Kind, start: Date, end: Date? = nil, value: Double? = nil) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end ?? start
        self.value = value
    }

    public init?(_ workout: WorkoutSession) {
        guard
            workout.source == .manualEntry || workout.source == .appleWatch,
            !workout.sets.isEmpty else { return nil }
        self.init(
            id: workout.id,
            kind: .strength,
            start: workout.startedAt,
            end: workout.endedAt
        )
    }

    public init(_ session: ConditioningSession) {
        let kind: Kind = switch session.activity.lowercased() {
        case "walk", "walking": .walking
        case "run", "running", "jogging": .running
        case "bike", "cycling", "biking": .cycling
        case "swim", "swimming": .swimming
        case "row", "rowing": .rowing
        case "mobility", "stretching", "flexibility": .flexibility
        default: .conditioning
        }
        self.init(
            id: session.id,
            kind: kind,
            start: session.startedAt,
            end: session.startedAt.addingTimeInterval(Double(session.durationSeconds))
        )
    }

    public init?(_ reading: BodyMeasurementReading) {
        guard reading.source == .manualEntry else { return nil }
        let kind: Kind
        let value: Double
        switch reading.kind {
        case .weight: (kind, value) = (.weight, reading.value)
        case .bodyFatPercent:
            guard reading.tapeMethod == nil else { return nil }
            (kind, value) = (.bodyFat, reading.value / 100)
        case .height: (kind, value) = (.height, reading.value)
        case .waist: (kind, value) = (.waist, reading.value)
        default: return nil
        }
        self.init(id: reading.id, kind: kind, start: reading.recordedAt, value: value)
    }

    public var syncID: String {
        "\(kind.isWorkout ? "workout" : kind.rawValue):\(id.uuidString)"
    }
}
