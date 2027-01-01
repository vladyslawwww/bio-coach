public import Foundation

/// The change someone wants in their body, and how fast. The direction follows from where they start.
public struct BodyGoal: Codable, Equatable, Sendable {
    public enum Measure: String, CaseIterable, Codable, Sendable {
        case weight
        case waist

        public var kind: BodyMeasurementKind {
            switch self {
            case .weight: .weight
            case .waist: .waist
            }
        }
    }

    public let measure: Measure
    public let start: Double
    public let startedOn: Date
    public let target: Double
    /// Always positive. Zero holds the current value.
    public let pacePerWeek: Double

    public init(
        measure: Measure,
        start: Double,
        startedOn: Date,
        target: Double,
        pacePerWeek: Double
    ) throws {
        guard
            measure.kind.accepts(start), measure.kind.accepts(target),
            pacePerWeek.isFinite, (0 ... 5).contains(pacePerWeek), (pacePerWeek == 0) == (start == target)
        else { throw DomainValidationError.invalidBodyGoal }
        self.measure = measure
        self.start = start
        self.startedOn = startedOn
        self.target = target
        self.pacePerWeek = pacePerWeek
    }

    public var changePerWeek: Double {
        target < start ? -pacePerWeek : pacePerWeek
    }

    /// Whether a changing measure got to the target or past it.
    public func hasArrived(at current: Double) -> Bool {
        pacePerWeek > 0 && (target < start ? current <= target : current >= target)
    }
}
