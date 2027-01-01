import Foundation

/// Major movement groups used to keep a short session balanced.
public enum TrainingCoverageGroup: String, Codable, Equatable, Sendable, CaseIterable {
    case lowerBody
    case hipHinge
    case push
    case pull
    case trunk
}
