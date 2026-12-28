import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readOverview() async -> BYOKToolExecutionOutcome {
        let now = Date()
        let scores = PillarScoringEngine().score(window: health.snapshots)
        let plans = await loadPlansSafe()
        let memories = await loadMemoriesSafe()
        let todaySnap = health.todaySnapshot
        let output: BYOKJSONValue = .object([
            "today": .string(DailyHealthSnapshot.dayIdentifier(for: now, calendar: .current)),
            "overall_score": .number(Double(scores.overall)),
            "workout_sessions_total": .number(Double(trainingStore.state.history.count)),
            "routines": .array(fitNotes.routines.map { .string($0.name) }),
            "today_steps": todaySnap?.measuredSteps.map { .number(Double($0)) } ?? .null,
            "today_sleep_hours": todaySnap?.sleep.map { .number($0.durationHours) } ?? .null,
            "today_calories": todaySnap?.nutrition.map { .number(Double($0.caloriesKcal)) } ?? .null,
            "planned_sessions_count": .number(Double(plans.count)),
            "memories_count": .number(Double(memories.count)),
        ])
        return BYOKToolExecutionOutcome(
            output: output,
            actionRecord: CoachToolActionRecord(
                toolName: "get_overview",
                title: "Read app overview",
                detail: "\(trainingStore.state.history.count) workouts · \(fitNotes.routines.count) routines"
            )
        )
    }

    func readWorkouts(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let limit = max(1, min(args["limit"]?.intValue ?? 10, 30))
        let filter = args["exercise"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let sessions = trainingStore.state.history.suffix(limit).reversed()
        let items: [BYOKJSONValue] = sessions.compactMap { session in
            let sets = session.sets.filter { set in
                guard let filter, !filter.isEmpty else { return true }
                return set.exerciseName.lowercased().contains(filter)
            }
            guard !sets.isEmpty else { return nil }
            let day = DailyHealthSnapshot.dayIdentifier(for: session.startedAt, calendar: .current)
            return .object([
                "session_id": .string(session.id.uuidString),
                "date": .string(day),
                "sets": .array(sets.map(encodeSet)),
            ])
        }
        return BYOKToolExecutionOutcome(
            output: .object(["workouts": .array(items)]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_workouts",
                title: "Read workout history",
                detail: "\(items.count) session\(items.count == 1 ? "" : "s")"
            )
        )
    }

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
                "date": .string(DailyHealthSnapshot.dayIdentifier(for: rec.date, calendar: .current)),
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

    private func encodeSet(_ set: ExerciseSetLog) -> BYOKJSONValue {
        .object([
            "set_id": .string(set.id.uuidString),
            "exercise": .string(set.exerciseName),
            "load_kg": .number(set.loadKg),
            "reps": .number(Double(set.reps)),
            "rir": .number(Double(set.rir)),
            "is_warmup": .bool(set.isWarmup),
            "note": set.note.map { .string($0) } ?? .null,
        ])
    }
}
