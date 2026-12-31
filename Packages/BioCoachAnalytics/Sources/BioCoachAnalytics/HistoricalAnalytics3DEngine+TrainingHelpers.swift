public import BioCoachDomain
public import Foundation

extension HistoricalAnalytics3DEngine {
    public struct TrainingSlice: Sendable {
        public let date: Date
        public let sets: [ExerciseSetLog]
    }

    static func primaryMuscle(of set: ExerciseSetLog) -> MuscleGroup? {
        set.muscleGroup
            ?? ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle
            ?? keywordMuscleMap.first { set.exerciseName.lowercased().contains($0.0) }?.1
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

    static func buildTrainingScatter(sessions: [TrainingSlice]) -> [ScatterPoint3D] {
        let timedSets: [(date: Date, set: ExerciseSetLog)] = sessions
            .sorted { $0.date < $1.date }
            .flatMap { session in
                session.sets.filter { $0.loadKg > 0 }.map { (session.date, $0) }
            }
        let sample = downsample(timedSets, maxCount: 36)
        guard
            let firstTime = sample.first?.date.timeIntervalSince1970,
            let lastTime = sample.last?.date.timeIntervalSince1970
        else { return [] }
        let timeSpan = max(1.0, lastTime - firstTime)
        let maxLoad = max(1.0, sample.map(\.set.loadKg).max() ?? 1.0)
        let maxE1RM = max(1.0, sample.map(\.set.estimatedOneRepMaxKg).max() ?? 1.0)
        return sample.map { entry in
            let set = entry.set
            let e1rm = set.estimatedOneRepMaxKg
            let timeNorm = lastTime > firstTime
                ? (entry.date.timeIntervalSince1970 - firstTime) / timeSpan
                : 0.5
            return ScatterPoint3D(
                id: set.id.uuidString,
                axisX: timeNorm,
                axisY: e1rm / maxE1RM,
                axisZ: set.loadKg / maxLoad,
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

    static func buildTrainingKPIs(sessions: [TrainingSlice]) -> [AnalyticsKPI] {
        let working = sessions.flatMap(\.sets)
        let tonnage = working.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
        let topE1RM = working.map { ($0.exerciseName, $0.estimatedOneRepMaxKg) }.max { $0.1 < $1.1 }
        let avgRIR: String = working.isEmpty
            ? "No data"
            : String(format: "%.1f", Double(working.map(\.rir).reduce(0, +)) / Double(working.count))
        return [
            AnalyticsKPI(
                id: "train-sets",
                title: "Working Sets",
                value: "\(working.count)",
                subtitle: sessions.count == 1 ? "1 session" : "\(sessions.count) sessions",
                pillarTag: "strength",
                numericValue: Double(working.count),
                unit: "sets"
            ),
            AnalyticsKPI(
                id: "train-volume",
                title: "Tonnage",
                value: formatTonnes(tonnage),
                subtitle: "Avg RIR \(avgRIR)",
                pillarTag: "physique",
                numericValue: tonnage,
                unit: "kg"
            ),
            AnalyticsKPI(
                id: "train-peak",
                title: "Peak e1RM",
                value: topE1RM.map { String(format: "%.0f kg", $0.1) } ?? "No data",
                subtitle: topE1RM?.0,
                pillarTag: "consistency",
                numericValue: topE1RM?.1,
                unit: "kg"
            ),
        ]
    }

    static func trainingInsight(
        sessions: [TrainingSlice],
        leadingRow: String?,
        range: AnalyticsTimeRange
    ) -> String {
        let workingCount = sessions.reduce(0) { $0 + $1.sets.count }
        guard workingCount > 0 else {
            return "No working sets match this muscle and time range."
        }
        let lead = leadingRow ?? "Training"
        let setsText = pluralCount(workingCount, "set")
        let sessionsText = pluralCount(sessions.count, "session")
        return "\(setsText) across \(sessionsText) (\(range.shortLabel)). Top: \(lead)."
    }

    private static func pluralCount(_ count: Int, _ noun: String) -> String {
        count == 1 ? "1 \(noun)" : "\(count) \(noun)s"
    }
}
