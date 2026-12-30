import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let progressTools = [
        tool(
            "get_competition_result",
            "Compare a supplied OpenIPF reference or omit it to read the saved selection.",
            props: ["reference": prop("string", "Result reference shown under Exercise comparisons")]
        ),
        tool(
            "set_competition_result",
            "Save a supplied OpenIPF result reference locally, or send null to clear. Never infer ownership.",
            props: ["reference": nullableGoal(type: "string", description: "Exact result key or null")],
            required: ["reference"]
        ),
        tool(
            "get_progress",
            "Read goals, training days, lifetime awards and streaks at the current target.",
            props: [:]
        ),
        tool(
            "set_progress_goals",
            "Set goals the user has chosen. Send null to clear a goal. Omitted values stay as they are.",
            props: [
                "workout_days_per_week": nullableGoal(
                    type: "integer",
                    description: "Strength training days, 1 to 7"
                ),
                "weight_change_kg_per_week": nullableGoal(
                    type: "number",
                    description: "Signed kg change per week"
                ),
            ]
        ),
    ]

    private static func nullableGoal(type: String, description: String) -> BYOKJSONValue {
        .object(["type": .array([.string(type), .string("null")]), "description": .string(description)])
    }
}

extension BioCoachAppToolExecutor {
    private struct GoalsUndo: Codable {
        let previous: ProgressGoals
        let applied: ProgressGoals
    }

    func progressMilestones() -> ProgressMilestones {
        ProgressMilestones(input: HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: Date(),
            calendar: health.calendar
        ))
    }

    func executeProgressTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "set_competition_result": await saveCompetitionResult(call.arguments)
        case "get_competition_result": await readCompetitionResult(call.arguments)
        case "get_progress": await readProgress()
        case "set_progress_goals": await writeProgressGoals(call.arguments)
        default: nil
        }
    }

    private func readProgress() async -> BYOKToolExecutionOutcome {
        await goals.refresh()
        let milestones = progressMilestones()
        var report = progressGoalsJSON(goals.current)
        report["training_days_this_week"] = .number(Double(milestones.trainingDaysThisWeek))
        report["milestones"] = .array(milestones.tracks.map { track in
            let streak = track.streak(workoutDaysPerWeek: goals.current.workoutDaysPerWeek)
            return .object([
                "streak": .object([
                    "unit": .string(track.weekly ? "week" : "day"),
                    "required_days": .number(Double(streak.target)),
                    "current": .number(Double(streak.current)),
                    "best": .number(Double(streak.best)),
                    "protected": .bool(streak.isProtected),
                    "last_seven_oldest_first": .array(streak.recent.map(BYOKJSONValue.bool)),
                ]),
                "track": .string(track.id),
                "days": .number(Double(track.count)),
                "earned": .array(track.earned.map { .number(Double($0)) }),
                "days_to_next": track.remainingDays.map { .number(Double($0)) } ?? .null,
                "next": track.next.map { .number(Double($0)) } ?? .null,
            ])
        })
        return BYOKToolExecutionOutcome(
            output: .object(report),
            actionRecord: CoachToolActionRecord(
                toolName: "get_progress", title: "Read progress", detail: "Goals and earned milestones"
            )
        )
    }

    private func writeProgressGoals(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let tool = "set_progress_goals"
        let days = args["workout_days_per_week"]
        let weight = args["weight_change_kg_per_week"]
        guard
            days != nil || weight != nil,
            days == nil || days == .null || days?.intValue != nil,
            weight == nil || weight == .null || weight?.doubleValue != nil
        else {
            return errorOutcome(tool: tool, message: "Provide at least one valid goal or null to clear it.")
        }
        await goals.refresh()
        let previous = goals.current
        let next = ProgressGoals(
            workoutDaysPerWeek: days == nil ? previous.workoutDaysPerWeek : days?.intValue,
            weightChangeKgPerWeek: weight == nil ? previous.weightChangeKgPerWeek : weight?.doubleValue
        )
        guard next.isValid else { return errorOutcome(
            tool: tool,
            message: "Goal is outside the supported range."
        ) }
        guard await goals.replace(next, ifCurrent: previous) else {
            return errorOutcome(tool: tool, message: goals.status ?? "Could not save goals.")
        }
        return BYOKToolExecutionOutcome(
            output: .object(progressGoalsJSON(next)),
            actionRecord: CoachToolActionRecord(
                toolName: tool,
                title: "Saved progress goals",
                detail: "Weight change or workout days updated.",
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: "restore_progress_goals", value: GoalsUndo(
                    previous: previous, applied: next
                ))
            )
        )
    }

    func undoProgressPayload(kind: String, value: String) async -> Bool? {
        if let routineResult = await undoDailyRoutinePayload(kind: kind, value: value) {
            return routineResult
        }
        return switch kind {
        case "undo_routine": await undoRoutineChange(value)
        case "restore_competition": undoCompetitionResult(value)
        case "restore_progress_goals": await undoProgressGoals(base64: value)
        default: nil
        }
    }

    func undoProgressGoals(base64: String) async -> Bool {
        guard let snapshot: GoalsUndo = decodeUndoPayload(base64: base64) else { return false }
        return await goals.replace(snapshot.previous, ifCurrent: snapshot.applied)
    }

    private func progressGoalsJSON(_ goals: ProgressGoals) -> [String: BYOKJSONValue] {
        [
            "workout_days_per_week": goals.workoutDaysPerWeek.map { .number(Double($0)) } ?? .null,
            "weight_change_kg_per_week": goals.weightChangeKgPerWeek.map { .number($0) } ?? .null,
        ]
    }
}
