import Foundation
import SpindleClew

/// JSON Schema definitions for all read and write tools exposed to the BYOK AI harness.
enum SpindleToolCatalog {
    static let all: [BYOKToolDefinition] = readTools + [
        appRecordsTool,
        appleHealthSeriesTool,
        clinicalRecordTool,
        recoveryMetricTool,
        habitReminderTool,
        preferredCalendarWindowTool,
        sessionMetadataTool,
    ] +
        appleHealthReadTools +
        progressPhotoTools + appSettingsTools + nutritionGoalTools + [nutritionSettingsTool] +
        trainingWriteTools +
        healthAndMemoryWriteTools +
        progressTools + recapTools + suggestionTools + dailyRoutineTools + foodTools + coachingTools +
        recordCorrectionTools +
        conditioningTools +
        mesocycleTools + gymTools + [gymFeeTool, routinePauseTool] + healthRecordTools + dayPlanningTools

    private static let readTools: [BYOKToolDefinition] = [
        tool("get_clew_profile", "Read the user's saved Clew Survey answers.", props: [:]),
        tool(
            "get_overview",
            "Get today's date, 5-pillar scores, workout summary, routines, health, schedule, and memories.",
            props: [:]
        ),
        tool(
            "get_workouts",
            "Read recent logged workouts and all sets (exercise, load_kg, reps, rir, warmup, note).",
            props: [
                "limit": prop("integer", "Max sessions to return (default 10)"),
                "exercise": prop("string", "Optional exercise name filter"),
            ]
        ),
        tool(
            "get_exercise_progress",
            "Get history, Est. 1RM, PRs and a next_target (load, reps, sets, why) for one exercise. "
                + "next_target uses today's logged energy.",
            props: [
                "exercise": prop("string", "Exercise name"),
                "soreness": prop("integer", "How sore the user says they are, 1 (fresh) to 5 (very sore)"),
            ],
            required: ["exercise"]
        ),
        tool(
            "analyze_training_progress",
            "Analyze 14-day frequency, weekly_volume (hard sets and volume zone for each muscle), "
                + "progressing vs stalled lifts, and style.",
            props: [:]
        ),
        tool(
            "get_routines",
            "List all saved workout routines and optionally search the built-in exercise catalog.",
            props: ["search_exercise": prop("string", "Optional exercise search query")]
        ),
        tool(
            "get_health",
            "Read daily health, water bottles, stack, caffeine, body metrics, and photo counts.",
            props: ["days": prop("integer", "Number of recent days to return (default 7)")]
        ),
        tool(
            "get_deep_analytics",
            "Run deep historical analysis of training, recovery, nutrition, or body. Also returns "
                + "links found between habits and the next day. A link is not proof of a cause.",
            props: [
                "lens": prop("string", "training, recovery, nutrition, or body"),
                "range": prop("string", "week, month, quarter, year, or all"),
                "muscle": prop("string", "Training muscle group, e.g. chest, quads, backLats"),
            ],
            required: ["lens"]
        ),
        tool(
            "get_schedule",
            "List all planned workout, walk, and recovery blocks on the schedule.",
            props: [:]
        ),
        tool(
            "get_calendar_conflicts",
            "Check 7 local days for calendar conflicts and suggest free slots from 07:00 to 21:00.",
            props: ["include_all_day": prop("boolean", "Include all-day calendar entries in the display")]
        ),
    ]

    private static let trainingWriteTools: [BYOKToolDefinition] = [
        tool(
            "log_set",
            "Log a set on a date (defaults to today). Returns session_id, set_id, and any PR badges.",
            props: setObservationFields.merging(newSetEquipmentFields) { _, field in field }.merging([
                "exercise": prop("string", "Exercise name"),
                "load_kg": prop("number", "Weight in kg (0 for bodyweight)"),
                "reps": prop("integer", "Repetitions completed"),
                "rir": prop("integer", "Reps in reserve 0-10 (defaults to user preferred RIR)"),
                "is_warmup": prop("boolean", "True if warmup set"),
                "note": prop("string", "Optional short set note"),
                "date": prop("string", "Optional YYYY-MM-DD date (defaults to today)"),
            ]) { _, requiredField in requiredField },
            required: ["exercise", "load_kg", "reps"]
        ),
        tool(
            "edit_set",
            "Edit an existing set by session_id and set_id (omitted fields stay unchanged).",
            props: setObservationFields.merging([
                "session_id": prop("string", "Workout session UUID"),
                "set_id": prop("string", "Set UUID"),
                "load_kg": prop("number", "Updated weight in kg"),
                "reps": prop("integer", "Updated reps"),
                "rir": prop("integer", "Optional updated RIR 0-10"),
                "is_warmup": prop("boolean", "Optional warmup flag"),
                "note": prop("string", "Optional updated note"),
            ]) { _, requiredField in requiredField },
            required: ["session_id", "set_id", "load_kg", "reps"]
        ),
        tool(
            "delete_set",
            "Delete a logged set by session_id and set_id.",
            props: [
                "session_id": prop("string", "Workout session UUID"),
                "set_id": prop("string", "Set UUID"),
            ],
            required: ["session_id", "set_id"]
        ),
        tool(
            "remove_exercise",
            "Remove an entire exercise and its sets from a workout date if added by mistake.",
            props: [
                "exercise": prop("string", "Exercise name to remove"),
                "date": prop("string", "Optional YYYY-MM-DD date (defaults to selected date)"),
            ],
            required: ["exercise"]
        ),
        tool(
            "save_routine",
            "Create or update a named workout routine with ordered exercises.",
            props: [
                "id": prop("string", "Optional existing routine UUID to update"),
                "name": prop("string", "Routine name, e.g. Push A"),
                "notes": prop("string", "Optional short routine note"),
                "exercises": .object([
                    "type": .string("array"),
                    "description": .string("Ordered exercises"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "name": prop("string", "Exercise name"),
                            "cue": prop(
                                "string",
                                "Setup, execution and why this exercise fits, max 480 chars"
                            ),
                            "video": prop("string", "Canonical YouTube URL returned by verify_demo"),
                            "image": prop("string", "Relevant exact image URL from research_topic"),
                            "sets": prop("integer", "Target sets (default 3)"),
                            "reps": prop("integer", "Minimum or fixed reps (defaults to user style)"),
                            "max_reps": prop("integer", "Optional upper rep target"),
                            "category": prop(
                                "string",
                                "Training category for default rep range, rest, and RIR"
                            ),
                            "target_rir": prop("integer", "Optional reps in reserve (0–10)"),
                            "load_kg": prop("number", "Optional target load in kg"),
                            "rest_seconds": prop("integer", "Rest seconds (defaults to user style)"),
                        ]),
                        "required": .array([.string("name")]),
                    ]),
                ]),
            ],
            required: ["name", "exercises"]
        ),
        tool(
            "delete_routine",
            "Delete a saved workout routine by ID or exact name.",
            props: ["id": prop("string", "Routine UUID"), "name": prop("string", "Routine name")]
        ),
        tool(
            "start_routine_today",
            "Load a saved routine onto today's Train log, optionally squeezed into an MVS gym time budget.",
            props: [
                "name": prop("string", "Routine name to load"),
                "available_minutes": prop(
                    "integer",
                    "Optional gym time budget in minutes (10-120) to compute a time-fitted MVS"
                ),
            ],
            required: ["name"]
        ),
        tool(
            "save_training_preferences",
            "Persist durable training defaults (RIR, rep range, rest) for Clew and Train UI.",
            props: [
                "category": prop(
                    "string",
                    "compound_strength, compound_hypertrophy, isolation_strength, isolation_hypertrophy"
                ),
                "preferred_rir": prop("integer", "Preferred working RIR 0-10 (e.g. 0 for failure)"),
                "rep_range_min": prop("integer", "Preferred minimum reps (e.g. 4)"),
                "rep_range_max": prop("integer", "Preferred maximum reps (e.g. 8)"),
                "default_rest_seconds": prop("integer", "Preferred rest seconds (e.g. 180)"),
                "notes": prop("string", "Optional short style summary"),
            ]
        ),
    ]

    static func tool(
        _ name: String,
        _ description: String,
        props: [String: BYOKJSONValue],
        required: [String] = []
    ) -> BYOKToolDefinition {
        var schema: [String: BYOKJSONValue] = [
            "type": .string("object"),
            "properties": .object(props),
        ]
        if !required.isEmpty {
            schema["required"] = .array(required.map { .string($0) })
        }
        return BYOKToolDefinition(name: name, description: description, parameters: .object(schema))
    }

    static func prop(_ type: String, _ description: String) -> BYOKJSONValue {
        .object(["type": .string(type), "description": .string(description)])
    }
}
