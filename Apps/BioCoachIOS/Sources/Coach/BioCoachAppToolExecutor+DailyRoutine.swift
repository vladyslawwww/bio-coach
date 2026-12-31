import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let dailyRoutineTools: [BYOKToolDefinition] = [
        tool(
            "get_daily_routine",
            "Read daily routine schedule, due/completed items, and 5-pillar goal calendar summary.",
            props: [
                "month": prop("string", "Optional YYYY-MM month for pillar calendar summary"),
            ]
        ),
        tool(
            "update_daily_routine",
            "Update daily routine slot hours, item cadence/slot/enabled state, or pillar thresholds.",
            props: [
                "morning_start_hour": prop("integer", "Morning start hour 0-11"),
                "daytime_start_hour": prop("integer", "Daytime start hour 10-16"),
                "evening_start_hour": prop("integer", "Evening start hour 16-23"),
                "item_id": prop(
                    "string",
                    "Optional item ID: weighIn, bodyMeasurements, moodEnergyCheckIn, "
                        + "morningSupplements, caffeineLog, hydrationTarget, workoutOrMVS, "
                        + "eveningSupplements, eveningCloseout"
                ),
                "cadence_days": prop("integer", "Repeat cadence in days (1-90) for item_id"),
                "enabled": prop("boolean", "Enable or disable item_id"),
                "slot": prop("string", "morning, daytime, or evening for item_id"),
                "daily_step_goal": prop("integer", "Daily step goal (1000-50000)"),
                "sleep_hours_goal": prop("number", "Sleep goal in hours (4.0-12.0)"),
                "weekly_workout_target": prop("integer", "Weekly workout target (1-7)"),
                "preferred_mvs_minutes": prop("integer", "Default gym MVS time budget in minutes (10-120)"),
            ]
        ),
        tool(
            "set_routine_reminders",
            "Enable or disable local routine and measurement reminders if iOS access is available.",
            props: ["enabled": prop("boolean", "Whether to send routine and measurement reminders")],
            required: ["enabled"]
        ),
        tool(
            "set_routine_item_status",
            "Mark a routine item completed, skipped (zero-shame), or open for a calendar day.",
            props: [
                "item_id": prop("string", "Routine item ID"),
                "status": prop("string", "completed, skipped, or open"),
                "date": prop("string", "Optional YYYY-MM-DD date (defaults to today)"),
            ],
            required: ["item_id", "status"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    private func routineInput(at now: Date) -> HistoricalAnalytics3DEngine.Input {
        HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: now,
            calendar: health.calendar
        )
    }

    func evaluatedRoutine() -> DailyRoutineEvaluation {
        DailyRoutineEvaluator.evaluate(
            archive: dailyRoutine.archive, input: routineInput(at: health.now())
        )
    }

    func readDailyRoutine(args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        await dailyRoutine.refresh()
        let now = health.now()
        let input = routineInput(at: now)
        let eval = evaluatedRoutine()
        let monthDate = parseMonthDate(args["month"]?.stringValue) ?? now
        let calendarMonth = PillarCalendarEngine.month(
            containing: monthDate,
            input: input,
            thresholds: dailyRoutine.archive.config.pillarThresholds
        )
        return BYOKToolExecutionOutcome(
            output: .object(buildDailyRoutinePayload(
                config: dailyRoutine.archive.config,
                eval: eval,
                month: calendarMonth
            )),
            actionRecord: CoachToolActionRecord(
                toolName: "get_daily_routine",
                title: "Read daily routine",
                detail: "\(eval.activeSlot.title) slot · \(eval.activeSlotDueCount) due"
            )
        )
    }

    private func buildDailyRoutinePayload(
        config: DailyRoutineConfig,
        eval: DailyRoutineEvaluation,
        month: PillarCalendarMonth
    ) -> [String: BYOKJSONValue] {
        let itemJSON: [BYOKJSONValue] = eval.items.map { item in
            .object([
                "id": .string(item.item.id),
                "title": .string(item.item.title),
                "slot": .string(item.item.slot.rawValue),
                "cadence_days": .number(Double(item.item.cadenceDays)),
                "status": .string(routineStatusLabel(item.status)),
                "detail": .string(item.detailText),
            ])
        }
        let pillarCounts = Dictionary(
            uniqueKeysWithValues: PillarKind.allCases.map {
                ($0.rawValue, BYOKJSONValue.number(Double(month.pillarMetCounts[$0, default: 0])))
            }
        )
        return [
            "day": .string(eval.dayID),
            "active_slot": .string(eval.activeSlot.rawValue),
            "morning_start_hour": .number(Double(config.morningStartHour)),
            "daytime_start_hour": .number(Double(config.daytimeStartHour)),
            "evening_start_hour": .number(Double(config.eveningStartHour)),
            "measurement_cadence_days": .number(Double(config.measurementCadenceDays)),
            "preferred_mvs_minutes": .number(Double(config.preferredMVSMinutes)),
            "items": .array(itemJSON),
            "calendar_full_sweep_days": .number(Double(month.fullSweepDays)),
            "calendar_pillar_met_days": .object(pillarCounts),
        ]
    }

    private func routineStatusLabel(_ status: RoutineItemStatus) -> String {
        switch status {
        case .due: "due"
        case .completedAuto: "completed_auto"
        case .completedManual: "completed_manual"
        case .skipped: "skipped"
        case let .notDueYet(days): "not_due_for_\(days)d"
        }
    }

    private func parseMonthDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = 1
        return health.calendar.date(from: comps)
    }
}
