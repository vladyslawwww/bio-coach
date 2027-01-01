import Foundation
import SpindleAnalytics
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
    func readOverview() async -> BYOKToolExecutionOutcome {
        let now = health.now()
        let week = pillarWeek(at: now)
        async let plans = loadPlansSafe()
        async let memories = loadMemoriesSafe()
        let todaySnap = health.todaySnapshot
        let output: BYOKJSONValue = await .object([
            "today": .string(DailyHealthSnapshot.dayIdentifier(for: now, calendar: health.calendar)),
            "timezone": .string(health.calendar.timeZone.identifier),
            "locale": .string(Locale.current.identifier),
            // Percent of each goal, as the day screen shows it. A pillar with no data is left out.
            "pillar_percent_today": .object(percents(week.last?.shownProgress ?? [:])),
            "pillar_percent_last_7_days": .object(percents(PillarCalendarEngine.averages(of: week))),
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
            let day = DailyHealthSnapshot.dayIdentifier(for: session.startedAt, calendar: health.calendar)
            return .object([
                "session_id": .string(session.id.uuidString),
                "started_at": .string(session.startedAt.ISO8601Format()),
                "duration_minutes": .number(Double(session.durationMinutes)),
                "ended_at": .string(session.endedAt.ISO8601Format()),
                "end_time_is_estimated": .bool(session.recordedEndAt == nil),
                "session_rpe": session.sessionRPE.map { .number(Double($0)) } ?? .null,
                "notes": session.sessionNotes.map(BYOKJSONValue.string) ?? .null,
                "source": .string(session.source.rawValue),
                "gym_id": session.venueID.map(BYOKJSONValue.string) ?? .null,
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

    private func encodeSet(_ set: ExerciseSetLog) -> BYOKJSONValue {
        let details = set.trainingDetails
        return .object([
            "gym_id": set.venueID.map(BYOKJSONValue.string) ?? .null,
            "machine_id": set.machineID.map(BYOKJSONValue.string) ?? .null,
            "category": details?.category.map { .string($0.rawValue) } ?? .null,
            "machine_name": details?.machineName.map(BYOKJSONValue.string) ?? .null,
            "gym_name": details?.gymName.map(BYOKJSONValue.string) ?? .null,
            "machine_settings": details?.machineSettings
                .map { .object($0.mapValues(BYOKJSONValue.string)) } ?? .null,
            "rpe": details?.rpe.map { .number(Double($0)) } ?? .null,
            "tempo": details?.tempo.map(BYOKJSONValue.string) ?? .null,
            "side": details?.side.map(BYOKJSONValue.string) ?? .null,
            "pain": details?.pain.map { .number(Double($0)) } ?? .null,
            "actual_rest_seconds": details?.restSeconds.map { .number(Double($0)) } ?? .null,
            "superset_group": details?.supersetGroup.map(BYOKJSONValue.string) ?? .null,
            "set_id": .string(set.id.uuidString),
            "exercise": .string(set.exerciseName),
            "load_kg": .number(set.loadKg),
            "reps": .number(Double(set.reps)),
            "rir": .number(Double(set.rir)),
            "is_warmup": .bool(set.isWarmup),
            "note": set.note.map { .string($0) } ?? .null,
        ])
    }

    private func pillarWeek(at now: Date) -> [PillarCalendarDay] {
        let start = health.calendar.date(byAdding: .day, value: -6, to: now) ?? now
        return PillarCalendarEngine.range(
            from: start,
            to: now,
            input: routineInput(at: now),
            thresholds: dailyRoutine.archive.config.pillarThresholds
        )
    }

    private func percents(_ progress: [PillarKind: Double]) -> [String: BYOKJSONValue] {
        Dictionary(uniqueKeysWithValues: progress.map {
            ($0.key.rawValue, .number(($0.value * 100).rounded()))
        })
    }
}
