public import BioCoachDomain
public import Foundation

/// Weekly muscle volume classification relative to MV, MEV, MAV, and MRV landmarks.
public enum VolumeZone: String, Codable, Equatable, Sendable, CaseIterable {
    case belowMV
    case maintenance
    case productive
    case approachingMRV
    case exceedsMRV

    public var displayName: String {
        switch self {
        case .belowMV: "Below MV"
        case .maintenance: "Maintenance"
        case .productive: "Productive (MEV-MAV)"
        case .approachingMRV: "Near MRV"
        case .exceedsMRV: "Over MRV"
        }
    }
}

/// Weekly hypertrophy volume summary for a single muscle group.
public struct MuscleVolumeSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: MuscleGroup {
        muscleGroup
    }

    public let muscleGroup: MuscleGroup
    /// Exact direct hard working sets (`1.0` per set).
    public let directSets: Double
    /// Exact fractional indirect working sets (`0.5` per secondary-muscle set).
    public let indirectSets: Double
    /// Exact total working sets (`directSets + indirectSets`) used for landmark classification.
    public let effectiveSets: Double
    /// Technique-adjusted stimulus set score kept separate from exact working set counts.
    public let techniqueWeightedSets: Double
    public let landmarks: VolumeLandmarks
    public let zone: VolumeZone
    public let averageStimulusQuality: Double
    public let averageRIR: Double

    public init(
        muscleGroup: MuscleGroup,
        directSets: Double,
        indirectSets: Double,
        techniqueWeightedSets: Double? = nil,
        landmarks: VolumeLandmarks,
        zone: VolumeZone,
        averageStimulusQuality: Double,
        averageRIR: Double
    ) {
        self.muscleGroup = muscleGroup
        self.directSets = directSets
        self.indirectSets = indirectSets
        effectiveSets = directSets + indirectSets
        self.techniqueWeightedSets = techniqueWeightedSets ?? (directSets + indirectSets)
        self.landmarks = landmarks
        self.zone = zone
        self.averageStimulusQuality = averageStimulusQuality
        self.averageRIR = averageRIR
    }
}

/// Trailing 7-day hypertrophy volume and landmark report across all muscle groups.
public struct HypertrophyWeeklyReport: Codable, Equatable, Sendable {
    public let weekStart: Date
    public let muscles: [MuscleVolumeSummary]
    public let totalHardSets: Int
    public let averageStimulusQuality: Double
    public let musclesOverMRV: [MuscleGroup]
    public let musclesUnderMEV: [MuscleGroup]

    public var effectiveSetsByMuscle: [MuscleGroup: Double] {
        Dictionary(uniqueKeysWithValues: muscles.map { ($0.muscleGroup, $0.effectiveSets) })
    }
}
