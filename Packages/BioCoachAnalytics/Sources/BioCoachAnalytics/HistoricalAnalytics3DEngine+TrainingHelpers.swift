import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func resolvePrimaryMuscle(for exerciseName: String) -> MuscleGroup {
        let lower = exerciseName.lowercased()
        if let exact = ExerciseCatalog.all.first(where: { $0.name.lowercased() == lower }) {
            return exact.primaryMuscle
        }
        if let partial = ExerciseCatalog.all.first(where: {
            lower.contains($0.name.lowercased()) || $0.name.lowercased().contains(lower)
        }) {
            return partial.primaryMuscle
        }
        return inferMuscleByKeyword(lower)
    }

    private static let keywordMuscleMap: [(String, MuscleGroup)] = [
        ("bench", .chest), ("chest", .chest), ("fly", .chest),
        ("squat", .quads), ("leg press", .quads), ("quad", .quads),
        ("deadlift", .hamstrings), ("rdl", .hamstrings), ("hamstring", .hamstrings),
        ("row", .backLats), ("pull", .backLats), ("lat", .backLats),
        ("press", .sideDelts), ("lateral", .sideDelts), ("delt", .sideDelts),
        ("curl", .biceps), ("tricep", .triceps), ("pushdown", .triceps), ("dip", .triceps),
        ("calf", .calves), ("glute", .glutes), ("hip thrust", .glutes),
    ]

    private static func inferMuscleByKeyword(_ lower: String) -> MuscleGroup {
        keywordMuscleMap.first { lower.contains($0.0) }?.1 ?? .upperBack
    }

    static func buildTrainingScatter(sessions: [WorkoutSession]) -> [ScatterPoint3D] {
        let workingSets = sessions.flatMap { $0.sets.filter { !$0.isWarmup && $0.loadKg > 0 } }
        let sample = downsample(workingSets, maxCount: 36)
        let maxLoad = max(1.0, sample.map(\.loadKg).max() ?? 1.0)
        let maxReps = max(1.0, Double(sample.map(\.reps).max() ?? 1))
        let maxE1RM = max(1.0, sample.map(\.estimatedOneRepMaxKg).max() ?? 1.0)
        return sample.map { set in
            let e1rm = set.estimatedOneRepMaxKg
            return ScatterPoint3D(
                id: set.id.uuidString,
                axisX: set.loadKg / maxLoad,
                axisY: e1rm / maxE1RM,
                axisZ: Double(set.reps) / maxReps,
                headline: set.exerciseName,
                detail: String(
                    format: "%.1f kg x %d (RIR %d) · e1RM %.1f kg",
                    set.loadKg,
                    set.reps,
                    set.rir,
                    e1rm
                ),
                pillarTag: "strength"
            )
        }
    }

    static func buildTrainingKPIs(sessions: [WorkoutSession]) -> [AnalyticsKPI] {
        let working = sessions.flatMap { $0.sets.filter { !$0.isWarmup } }
        let tonnage = working.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
        let topE1RM = working.map { ($0.exerciseName, $0.estimatedOneRepMaxKg) }.max { $0.1 < $1.1 }
        let avgRIR: String = working.isEmpty
            ? "No data"
            : String(format: "%.1f", Double(working.map(\.rir).reduce(0, +)) / Double(working.count))
        return [
            AnalyticsKPI(
                id: "train-sets",
                title: "Hard Sets",
                value: "\(working.count)",
                subtitle: "\(sessions.count) sessions",
                pillarTag: "strength"
            ),
            AnalyticsKPI(
                id: "train-volume",
                title: "Tonnage",
                value: formatTonnes(tonnage),
                subtitle: "Avg RIR \(avgRIR)",
                pillarTag: "physique"
            ),
            AnalyticsKPI(
                id: "train-peak",
                title: "Peak e1RM",
                value: topE1RM.map { String(format: "%.0f kg", $0.1) } ?? "No data",
                subtitle: topE1RM?.0,
                pillarTag: "consistency"
            ),
        ]
    }
}
