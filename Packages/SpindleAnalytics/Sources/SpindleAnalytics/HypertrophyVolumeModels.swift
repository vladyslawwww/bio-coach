public import SpindleDomain

/// Where a week of hard sets sits between maintaining a muscle and doing more than it can recover from.
public enum VolumeZone: String, Equatable, Sendable {
    case belowMaintenance = "below_maintenance"
    case maintenance
    case productive
    case nearLimit = "near_limit"
    case overLimit = "over_limit"
}

/// Hard sets for one muscle over the last 7 days.
public struct MuscleVolumeSummary: Equatable, Sendable {
    public let muscleGroup: MuscleGroup
    /// Sets where the muscle does the main work.
    public let directSets: Int
    /// Sets where the muscle assists, each counted as half.
    public let indirectSets: Double
    public let landmarks: VolumeLandmarks

    public var effectiveSets: Double {
        Double(directSets) + indirectSets
    }

    public var zone: VolumeZone {
        HypertrophyVolumeEngine.classify(effectiveSets: effectiveSets, landmarks: landmarks)
    }
}
