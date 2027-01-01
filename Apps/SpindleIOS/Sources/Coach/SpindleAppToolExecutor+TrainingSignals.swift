import Foundation
import SpindleAnalytics
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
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
                "reps": .number(Double(rec.totalReps)),
            ])
        }
        let output: BYOKJSONValue = .object([
            "exercise": .string(name),
            "total_sessions": .number(Double(prs.sessionCount)),
            "total_working_sets": .number(Double(prs.totalWorkingSets)),
            "max_reps": prs.maxReps.map { .number(Double($0)) } ?? .null,
            "max_weight_kg": prs.maxWeightKg.map { .number($0) } ?? .null,
            "max_weight_reps": prs.maxWeightReps.map { .number(Double($0)) } ?? .null,
            "best_est_1rm_kg": prs.bestEstimated1RMKg.map { .number($0) } ?? .null,
            "max_set_volume_kg": prs.maxSetVolumeKg.map { .number($0) } ?? .null,
            "sessions": .array(points),
            "next_target": nextTarget(exercise: name, soreness: args["soreness"]?.intValue),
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

    /// What to aim for next time, from the last logged sets, today's energy and any soreness they mention.
    private func nextTarget(exercise: String, soreness: Int?) -> BYOKJSONValue {
        let neutral = TrainingRecoveryFeedback.neutral
        let next = TrainingProgressionEngine.recommend(
            history: trainingStore.state.history,
            exerciseName: exercise,
            feedback: TrainingRecoveryFeedback(
                soreness: soreness ?? neutral.soreness,
                energy: health.todaySnapshot?.mood?.energyScore ?? neutral.energy
            )
        )
        return .object([
            "action": .string(next.action.rawValue),
            "load_kg": next.target.loadKg.map(BYOKJSONValue.number) ?? .null,
            "reps": .number(Double(next.target.reps)),
            "sets": .number(Double(next.target.sets)),
            "why": .string(next.explanation),
        ])
    }

    /// Hard sets for each muscle trained this week, next to the range that suits most lifters.
    private func weeklyVolume(now: Date) -> BYOKJSONValue {
        .array(HypertrophyVolumeEngine.summarize(sessions: trainingStore.state.history, referenceDate: now)
            .map {
                .object([
                    "muscle": .string($0.muscleGroup.rawValue),
                    "hard_sets": .number($0.effectiveSets),
                    "zone": .string($0.zone.rawValue),
                    "productive_from": .number(Double($0.landmarks.mev)),
                    "productive_to": .number(Double($0.landmarks.mavHigh)),
                ])
            })
    }

    func readTrainingProgressAnalysis() async -> BYOKToolExecutionOutcome {
        let now = Date()
        let report = ProactiveCoachEngine.analyzeProgress(sessions: trainingStore.state.history, now: now)
        let style = await loadTrainingStyleSafe()
        let output: BYOKJSONValue = .object([
            "sessions_last_14_days": .number(Double(report.sessionsLast14Days)),
            "working_sets_last_7_days": .number(Double(report.workingSetsLast7Days)),
            "weekly_volume": weeklyVolume(now: now),
            "hard_sets_without_known_muscle": .number(Double(HypertrophyVolumeEngine.unassignedSets(
                sessions: trainingStore.state.history, referenceDate: now
            ))),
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
