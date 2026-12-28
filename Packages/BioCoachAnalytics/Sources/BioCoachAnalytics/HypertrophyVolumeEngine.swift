public import BioCoachDomain
public import Foundation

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
        var weighted: [MuscleGroup: Double] = [:]
        var qualitySum: [MuscleGroup: Double] = [:]
        var rirSum: [MuscleGroup: Double] = [:]
        var directCounts: [MuscleGroup: Int] = [:]
    }

    private static func accumulate(_ sets: [ExerciseSetLog]) -> MuscleTotals {
        var totals = MuscleTotals()
        for set in sets {
            let catalogDef = ExerciseCatalog.match(name: set.exerciseName)
            guard let primary = catalogDef?.primaryMuscle ?? set.muscleGroup else {
                continue
            }
            let multiplier = set.technique.effectiveSetMultiplier
            totals.direct[primary, default: 0] += 1.0
            totals.weighted[primary, default: 0] += multiplier
            totals.qualitySum[primary, default: 0] += set.stimulusQuality
            totals.rirSum[primary, default: 0] += Double(set.rir)
            totals.directCounts[primary, default: 0] += 1
            for secondary in catalogDef?.secondaryMuscles ?? [] where secondary != primary {
                totals.indirect[secondary, default: 0] += indirectSetWeight
                totals.weighted[secondary, default: 0] += indirectSetWeight * multiplier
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
        let directValue = totals.direct[muscle] ?? 0
        let indirectValue = totals.indirect[muscle] ?? 0
        let weightedValue = ((totals.weighted[muscle] ?? 0) * 100.0).rounded() / 100.0
        let count = totals.directCounts[muscle] ?? 0
        let avgQuality = count > 0 ? (totals.qualitySum[muscle] ?? 0) / Double(count) : 0
        let avgRIR = count > 0 ? (totals.rirSum[muscle] ?? 0) / Double(count) : 0
        let effectiveSets = [directValue, indirectValue].reduce(0.0, +)
        let zone = classify(effectiveSets: effectiveSets, landmarks: landmarks)
        return MuscleVolumeSummary(
            muscleGroup: muscle,
            directSets: directValue,
            indirectSets: indirectValue,
            techniqueWeightedSets: weightedValue,
            landmarks: landmarks,
            zone: zone,
            averageStimulusQuality: avgQuality,
            averageRIR: avgRIR
        )
    }
}
