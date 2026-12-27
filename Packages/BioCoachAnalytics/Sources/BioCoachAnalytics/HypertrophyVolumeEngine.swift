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
    public let directSets: Double
    public let indirectSets: Double
    public let effectiveSets: Double
    public let landmarks: VolumeLandmarks
    public let zone: VolumeZone
    public let averageStimulusQuality: Double
    public let averageRIR: Double

    public init(
        muscleGroup: MuscleGroup,
        directSets: Double,
        indirectSets: Double,
        landmarks: VolumeLandmarks,
        zone: VolumeZone,
        averageStimulusQuality: Double,
        averageRIR: Double
    ) {
        self.muscleGroup = muscleGroup
        self.directSets = directSets
        self.indirectSets = indirectSets
        effectiveSets = directSets + indirectSets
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

/// Pure deterministic weekly direct + fractional indirect volume analyzer.
public enum HypertrophyVolumeEngine {
    public static let hardSetMaxRIR = 4
    public static let indirectSetWeight = 0.5

    /// Classifies effective weekly sets against MV, MEV, MAV, and MRV landmarks.
    public static func classify(
        effectiveSets: Double,
        landmarks: VolumeLandmarks
    ) -> VolumeZone {
        if effectiveSets > Double(landmarks.mrv) {
            return .exceedsMRV
        }
        if effectiveSets >= Double(landmarks.mavHigh) {
            return .approachingMRV
        }
        if effectiveSets >= Double(landmarks.mev) {
            return .productive
        }
        if effectiveSets >= Double(landmarks.mv) {
            return .maintenance
        }
        return .belowMV
    }

    /// Aggregates hard working sets across the trailing 7 days ending at `referenceDate`.
    public static func summarize(
        sessions: [WorkoutSession],
        referenceDate: Date,
        calendar: Calendar = .current,
        customLandmarks: [MuscleGroup: VolumeLandmarks] = [:]
    ) -> HypertrophyWeeklyReport {
        let weekStart = calendar.date(byAdding: .day, value: -7, to: referenceDate) ?? referenceDate
        let windowSets = sessions
            .filter { $0.startedAt >= weekStart && $0.startedAt <= referenceDate }
            .flatMap(\.sets)
            .filter { $0.rir <= hardSetMaxRIR }

        let totals = accumulate(windowSets)
        let summaries = MuscleGroup.allCases.map { muscle in
            buildSummary(muscle: muscle, totals: totals, customLandmarks: customLandmarks)
        }
        let totalQuality = windowSets.isEmpty
            ? 0
            : windowSets.reduce(0.0) { $0 + $1.stimulusQuality } / Double(windowSets.count)

        return HypertrophyWeeklyReport(
            weekStart: weekStart,
            muscles: summaries,
            totalHardSets: windowSets.count,
            averageStimulusQuality: totalQuality,
            musclesOverMRV: summaries.filter { $0.zone == .exceedsMRV }.map(\.muscleGroup),
            musclesUnderMEV: summaries
                .filter { $0.effectiveSets > 0 && ($0.zone == .belowMV || $0.zone == .maintenance) }
                .map(\.muscleGroup)
        )
    }

    private struct MuscleTotals {
        var direct: [MuscleGroup: Double] = [:]
        var indirect: [MuscleGroup: Double] = [:]
        var qualitySum: [MuscleGroup: Double] = [:]
        var rirSum: [MuscleGroup: Double] = [:]
        var directCounts: [MuscleGroup: Int] = [:]
    }

    private static func accumulate(_ sets: [ExerciseSetLog]) -> MuscleTotals {
        var totals = MuscleTotals()
        for set in sets {
            let catalogDef = ExerciseCatalog.match(name: set.exerciseName)
            guard let primary = set.muscleGroup ?? catalogDef?.primaryMuscle else {
                continue
            }
            let multiplier = set.technique.effectiveSetMultiplier
            totals.direct[primary, default: 0] += multiplier
            totals.qualitySum[primary, default: 0] += set.stimulusQuality
            totals.rirSum[primary, default: 0] += Double(set.rir)
            totals.directCounts[primary, default: 0] += 1
            for secondary in catalogDef?.secondaryMuscles ?? [] where secondary != primary {
                totals.indirect[secondary, default: 0] += indirectSetWeight * multiplier
            }
        }
        return totals
    }

    private static func buildSummary(
        muscle: MuscleGroup,
        totals: MuscleTotals,
        customLandmarks: [MuscleGroup: VolumeLandmarks]
    ) -> MuscleVolumeSummary {
        let landmarks = customLandmarks[muscle] ?? muscle.defaultLandmarks
        let directValue = roundTenth(totals.direct[muscle] ?? 0)
        let indirectValue = roundTenth(totals.indirect[muscle] ?? 0)
        let count = totals.directCounts[muscle] ?? 0
        let avgQuality = count > 0 ? (totals.qualitySum[muscle] ?? 0) / Double(count) : 0
        let avgRIR = count > 0 ? (totals.rirSum[muscle] ?? 0) / Double(count) : 0
        let zone = classify(effectiveSets: directValue + indirectValue, landmarks: landmarks)
        return MuscleVolumeSummary(
            muscleGroup: muscle,
            directSets: directValue,
            indirectSets: indirectValue,
            landmarks: landmarks,
            zone: zone,
            averageStimulusQuality: avgQuality,
            averageRIR: avgRIR
        )
    }

    private static func roundTenth(_ value: Double) -> Double {
        (value * 10.0).rounded() / 10.0
    }
}
