import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

extension SpindleToolCatalog {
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
            "Read the wanted result, pillar goals, their limits, what each pillar means and what fills it, "
                + "training days, upcoming milestones with pace-based date ranges, and earned milestones.",
            props: [:]
        ),
        tool(
            "set_goals",
            "Set the goals the user agreed to. Omitted values stay as they are. Food follows the result.",
            props: [
                "result_measure": prop("string", "weight, waist, or none to remove the result"),
                "target": prop("number", "Wanted value in kg, or cm for waist. The current value holds it"),
                "pace_per_week": prop("number", "Kg or cm a week, always positive. Needed with a target"),
                "daily_steps": prop("integer", "1000 to 50000"),
                "workouts_per_week": prop("integer", "1 to 7"),
                "check_ins_per_week": prop("integer", "1 to 7"),
                "sleep_hours": prop("number", "4 to 12"),
            ]
        ),
    ]

    private static func nullableGoal(type: String, description: String) -> BYOKJSONValue {
        .object(["type": .array([.string(type), .string("null")]), "description": .string(description)])
    }
}

extension SpindleAppToolExecutor {
    func progressMilestones() -> ProgressMilestones {
        ProgressMilestones(input: routineInput(at: health.now()), bodyGoal: goals.result)
    }

    func executeProgressTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "set_competition_result": await saveCompetitionResult(call.arguments)
        case "get_competition_result": await readCompetitionResult(call.arguments)
        case "get_progress": await readProgress()
        case "set_goals": await writeGoals(call)
        case "get_recaps": await executeRecapTool(call)
        default: await executeSuggestionTool(call)
        }
    }

    private func readProgress() async -> BYOKToolExecutionOutcome {
        await goals.refresh()
        let milestones = progressMilestones()
        var report = goalsJSON()
        report["training_days_this_week"] = .number(Double(milestones.trainingDaysThisWeek))
        report["next_milestone"] = milestones.next.map(milestoneJSON) ?? .null
        report["milestones"] = .array(milestones.items.map(milestoneJSON))
        report["earned_milestones"] = .array(milestones.earned.map { item in
            .object([
                "id": .string(item.id),
                "kind": .string(item.kind.rawValue),
                "pillar": .string(item.pillar.rawValue),
                "title": .string(item.title),
                "value": .number(item.value),
                "unit": .string(item.unit.symbol),
            ])
        })
        return BYOKToolExecutionOutcome(
            output: .object(report),
            actionRecord: ClewToolActionRecord(
                toolName: "get_progress", title: "Read progress", detail: "Goals and milestones"
            )
        )
    }

    private func milestoneJSON(_ item: ProgressMilestones.Item) -> BYOKJSONValue {
        func day(_ date: Date?) -> BYOKJSONValue {
            date
                .map { .string(DailyHealthSnapshot.dayIdentifier(for: $0, calendar: health.calendar)) } ??
                .null
        }
        return .object([
            "id": .string(item.id),
            "kind": .string(item.kind.rawValue),
            "pillar": .string(item.pillar.rawValue),
            "title": .string(item.title),
            "unit": .string(item.unit.symbol),
            "start": .number(item.start),
            "current": .number(item.current),
            "target": .number(item.target),
            "remaining": .number(item.remaining),
            "progress": .number(item.progress),
            "remaining_text": .string(item.remainingText),
            "done_text": .string(item.doneText),
            "expected_from": day(item.expectedDates?.lowerBound),
            "expected_to": day(item.expectedDates?.upperBound),
            "earned": .array(item.earned.map(BYOKJSONValue.number)),
        ])
    }

    func undoProgressPayload(kind: String, value: String) async -> Bool? {
        if let routineResult = await undoDailyRoutinePayload(kind: kind, value: value) {
            return routineResult
        }
        return switch kind {
        case "undo_routine": await undoRoutineChange(value)
        case "restore_competition": undoCompetitionResult(value)
        case "restore_goals": await undoGoals(value)
        case "undo_suggestion": await undoSuggestion(value)
        default: nil
        }
    }
}
