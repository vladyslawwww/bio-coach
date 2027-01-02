public import Foundation
public import SpindleDomain

public extension ProactiveClewEngine {
    static func analyzeProgress(
        sessions: [WorkoutSession],
        now: Date
    ) -> TrainingProgressReport {
        let eligible = sessions.filter { $0.startedAt <= now }
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)
        let fourteenDaysAgo = now.addingTimeInterval(-14 * 86400)
        let fourWeeksAgo = now.addingTimeInterval(-28 * 86400)
        let recent14 = eligible.filter { $0.startedAt >= fourteenDaysAgo && !$0.sets.isEmpty }
        let recent7 = eligible.filter { $0.startedAt >= sevenDaysAgo }
        let working7 = recent7.flatMap(\.sets).filter { !$0.isWarmup }

        let uniqueNames = Array(Set(eligible.flatMap(\.sets).map(\.exerciseName))).sorted()
        var progressing: [String] = []
        var stalled: [String] = []
        for name in uniqueNames {
            let records = ExerciseProgressAnalytics.history(forExerciseName: name, in: eligible)
            guard records.count >= 3 else { continue }
            // A lift that was dropped is not stalled.
            guard let last = records.last, last.date >= fourWeeksAgo else { continue }
            let last3 = records.suffix(3).map(\.bestEstimated1RMKg)
            if last3[2] > last3[0] + 0.5 {
                progressing.append(name)
            } else if last3[2] <= last3[0] + 0.1, last3[1] <= last3[0] + 0.1 {
                stalled.append(name)
            }
        }

        return TrainingProgressReport(
            sessionsLast14Days: recent14.count,
            workingSetsLast7Days: working7.count,
            progressingExercises: progressing,
            stalledExercises: stalled
        )
    }
}
