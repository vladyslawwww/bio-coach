public import BioCoachDomain
import Foundation

public struct MidweekPatternReview: Equatable, Sendable {
    public let timelyFinding: CorrelationFinding?
    public let deferredFindings: [CorrelationFinding]

    public init(findings: [CorrelationFinding], weekday: Int) {
        let ordered = findings.sorted {
            if abs($0.effectDelta) == abs($1.effectDelta) {
                return $0.id < $1.id
            }
            return abs($0.effectDelta) > abs($1.effectDelta)
        }
        if
            (3 ... 5).contains(weekday), let first = ordered.first,
            first.sampleSize >= 6, abs(first.effectDelta) >= 0.20
        {
            timelyFinding = first
            deferredFindings = Array(ordered.dropFirst())
        } else {
            timelyFinding = nil
            deferredFindings = ordered
        }
    }
}
