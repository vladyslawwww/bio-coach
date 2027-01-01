public import Foundation
public import SpindleDomain

/// Pure deterministic weekly direct (1.0) + fractional indirect (0.5) volume analyzer.
public enum HypertrophyVolumeEngine {
    public static let hardSetMaxRIR = 4
    public static let indirectSetWeight = 0.5

    /// Classifies exact effective weekly sets against MV, MEV, MAV, and MRV landmarks.
    public static func classify(
        effectiveSets: Double,
        landmarks: VolumeLandmarks
    ) -> VolumeZone {
        if effectiveSets > Double(landmarks.mrv) {
            return .overLimit
        }
        if effectiveSets >= Double(landmarks.mavHigh) {
            return .nearLimit
        }
        if effectiveSets >= Double(landmarks.mev) {
            return .productive
        }
        if effectiveSets >= Double(landmarks.mv) {
            return .maintenance
        }
        return .belowMaintenance
    }

    /// Every muscle trained in the 7 days ending at `referenceDate`, in the catalog's order.
    public static func summarize(sessions: [WorkoutSession], referenceDate: Date) -> [MuscleVolumeSummary] {
        var direct: [MuscleGroup: Int] = [:]
        var indirect: [MuscleGroup: Double] = [:]
        for set in hardSets(in: sessions, referenceDate: referenceDate) {
            let exercise = ExerciseCatalog.match(name: set.exerciseName)
            guard let primary = muscle(of: set) else { continue }
            direct[primary, default: 0] += 1
            for secondary in exercise?.secondaryMuscles ?? [] where secondary != primary {
                indirect[secondary, default: 0] += indirectSetWeight
            }
        }
        return MuscleGroup.allCases
            .filter { direct[$0] != nil || indirect[$0] != nil }
            .map { muscle in
                MuscleVolumeSummary(
                    muscleGroup: muscle,
                    directSets: direct[muscle] ?? 0,
                    indirectSets: indirect[muscle] ?? 0,
                    landmarks: muscle.defaultLandmarks
                )
            }
    }

    /// Hard sets in the same 7 days whose exercise has no known muscle, so no total includes them.
    public static func unassignedSets(sessions: [WorkoutSession], referenceDate: Date) -> Int {
        hardSets(in: sessions, referenceDate: referenceDate).count { muscle(of: $0) == nil }
    }

    private static func muscle(of set: ExerciseSetLog) -> MuscleGroup? {
        set.muscleGroup ?? ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle
    }

    private static func hardSets(in sessions: [WorkoutSession], referenceDate: Date) -> [ExerciseSetLog] {
        let weekStart = referenceDate.addingTimeInterval(-7 * 86400)
        return sessions
            .filter { (weekStart ... referenceDate).contains($0.startedAt) }
            .flatMap(\.sets)
            .filter { $0.rir <= hardSetMaxRIR && !$0.isWarmup }
    }
}
