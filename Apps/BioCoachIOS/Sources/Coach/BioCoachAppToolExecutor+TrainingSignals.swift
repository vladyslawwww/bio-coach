import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readExerciseProgress(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let name = args["exercise"]?.stringValue ?? ""
        let history = ExerciseProgressAnalytics.history(
            forExerciseName: name,
            in: trainingStore.state.history
        )
        let prs = ExerciseProgressAnalytics.personalRecords(
            forExerciseName: name,
            in: trainingStore.state.history
        )
        let points: [BYOKJSONValue] = history.suffix(20).map { rec in
            .object([
                "date": .string(DailyHealthSnapshot.dayIdentifier(for: rec.date, calendar: health.calendar)),
                "best_weight_kg": .number(rec.bestWeightKg),
                "est_1rm_kg": .number(rec.bestEstimated1RMKg),
                "volume_kg": .number(rec.totalVolumeKg),
                "sets_count": .number(Double(rec.sets.count)),
            ])
        }
        let output: BYOKJSONValue = .object([
            "exercise": .string(name),
            "max_weight_kg": prs.maxWeightKg.map { .number($0) } ?? .null,
            "best_est_1rm_kg": prs.bestEstimated1RMKg.map { .number($0) } ?? .null,
            "max_set_volume_kg": prs.maxSetVolumeKg.map { .number($0) } ?? .null,
            "sessions": .array(points),
        ])
        return BYOKToolExecutionOutcome(
            output: output,
            actionRecord: CoachToolActionRecord(
                toolName: "get_exercise_progress",
                title: "Checked \(name) progress",
                detail: "\(history.count) session\(history.count == 1 ? "" : "s")"
            )
        )
    }

    func readTrainingProgressAnalysis() async -> BYOKToolExecutionOutcome {
        let now = Date()
        let report = ProactiveCoachEngine.analyzeProgress(sessions: trainingStore.state.history, now: now)
        let style = await loadTrainingStyleSafe()
        let muscleObj = report.setsByMuscleLast7Days.mapValues { BYOKJSONValue.number(Double($0)) }
        let output: BYOKJSONValue = .object([
            "sessions_last_14_days": .number(Double(report.sessionsLast14Days)),
            "working_sets_last_7_days": .number(Double(report.workingSetsLast7Days)),
            "sets_by_muscle_last_7_days": .object(muscleObj),
            "progressing_exercises": .array(report.progressingExercises.map { .string($0) }),
            "stalled_exercises": .array(report.stalledExercises.map { .string($0) }),
            "training_style": .string(style.summaryText),
        ])
        return BYOKToolExecutionOutcome(
            output: output,
            actionRecord: CoachToolActionRecord(
                toolName: "analyze_training_progress",
                title: "Analyzed progress",
                detail: "\(report.sessionsLast14Days) sessions · \(report.workingSetsLast7Days) sets/wk"
            )
        )
    }
}
