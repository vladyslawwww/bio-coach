import BioCoachCoach
import Foundation

/// JSON Schema definitions for all read and write tools exposed to the BYOK AI harness.
enum BioCoachToolCatalog {
    static let all: [BYOKToolDefinition] = readTools + trainingWriteTools + healthAndMemoryWriteTools

    private static let readTools: [BYOKToolDefinition] = [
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
            "Get chronological history, Est. 1RM progression, and all-time PRs for one exercise.",
            props: ["exercise": prop("string", "Exercise name")],
            required: ["exercise"]
        ),
        tool(
            "analyze_training_progress",
            "Analyze 14-day frequency, 7-day muscle sets, progressing vs stalled lifts, and style.",
            props: [:]
        ),
        tool(
            "get_routines",
            "List all saved workout routines and optionally search the built-in exercise catalog.",
            props: ["search_exercise": prop("string", "Optional exercise search query")]
        ),
        tool(
            "get_health",
            "Read recent daily health: steps, sleep, HRV/RHR, Fitatu calories/macros, mood, and weight.",
            props: ["days": prop("integer", "Number of recent days to return (default 7)")]
        ),
        tool(
            "get_schedule",
            "List all planned workout, walk, and recovery blocks on the schedule.",
            props: [:]
        ),
        tool(
            "get_calendar_conflicts",
            "Inspect Apple Calendar busy windows for 7 days, detect conflicts, and suggest free slots.",
            props: [:]
        ),
    ]

    private static let trainingWriteTools: [BYOKToolDefinition] = [
        tool(
            "log_set",
            "Log a set on a date (defaults to today). Returns session_id, set_id, and any PR badges.",
            props: [
                "exercise": prop("string", "Exercise name"),
                "load_kg": prop("number", "Weight in kg (0 for bodyweight)"),
                "reps": prop("integer", "Repetitions completed"),
                "rir": prop("integer", "Reps in reserve 0-10 (defaults to user preferred RIR)"),
                "is_warmup": prop("boolean", "True if warmup set"),
                "note": prop("string", "Optional short set note"),
                "date": prop("string", "Optional YYYY-MM-DD date (defaults to today)"),
            ],
            required: ["exercise", "load_kg", "reps"]
        ),
        tool(
            "edit_set",
            "Edit an existing set by session_id and set_id (omitted fields stay unchanged).",
            props: [
                "session_id": prop("string", "Workout session UUID"),
                "set_id": prop("string", "Set UUID"),
                "load_kg": prop("number", "Updated weight in kg"),
                "reps": prop("integer", "Updated reps"),
                "rir": prop("integer", "Optional updated RIR 0-10"),
                "is_warmup": prop("boolean", "Optional warmup flag"),
                "note": prop("string", "Optional updated note"),
            ],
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
                            "sets": prop("integer", "Target sets (default 3)"),
                            "reps": prop("integer", "Target reps (defaults to user style)"),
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
            "Load a saved routine's exercises directly onto today's Train log.",
            props: ["name": prop("string", "Routine name to load")],
            required: ["name"]
        ),
        tool(
            "save_training_preferences",
            "Persist durable training defaults (RIR, rep range, rest) for Coach and Train UI.",
            props: [
                "preferred_rir": prop("integer", "Preferred working RIR 0-10 (e.g. 0 for failure)"),
                "rep_range_min": prop("integer", "Preferred minimum reps (e.g. 4)"),
                "rep_range_max": prop("integer", "Preferred maximum reps (e.g. 8)"),
                "default_rest_seconds": prop("integer", "Preferred rest seconds (e.g. 180)"),
                "notes": prop("string", "Optional short style summary"),
            ]
        ),
    ]

    private static let healthAndMemoryWriteTools: [BYOKToolDefinition] = [
        tool(
            "schedule_session",
            "Schedule a gym, walk, or recovery block (syncs to Apple Calendar when authorized).",
            props: [
                "kind": prop("string", "gym, walk, or standingBreak"),
                "date": prop("string", "YYYY-MM-DD"),
                "hour": prop("integer", "Start hour 0-23"),
                "minute": prop("integer", "Start minute 0-59 (default 0)"),
                "duration_minutes": prop("integer", "Duration in minutes (default 45)"),
            ],
            required: ["kind", "date", "hour"]
        ),
        tool(
            "reschedule_session",
            "Move or shorten an existing scheduled block by UUID (updates Apple Calendar when linked).",
            props: [
                "id": prop("string", "Planned block UUID"),
                "date": prop("string", "New YYYY-MM-DD date"),
                "hour": prop("integer", "New start hour 0-23"),
                "minute": prop("integer", "New start minute 0-59 (default 0)"),
                "duration_minutes": prop("integer", "Optional updated duration in minutes"),
            ],
            required: ["id", "date", "hour"]
        ),
        tool(
            "delete_planned_session",
            "Remove a scheduled session by its UUID.",
            props: ["id": prop("string", "Planned block UUID")],
            required: ["id"]
        ),
        tool(
            "log_check_in",
            "Log today's subjective mood, energy, and stress check-in (each 1-5).",
            props: [
                "mood": prop("integer", "Mood 1-5"),
                "energy": prop("integer", "Energy 1-5"),
                "stress": prop("integer", "Stress 1-5 (1 calm, 5 high)"),
            ],
            required: ["mood", "energy", "stress"]
        ),
        tool(
            "log_wellness",
            "Log water intake (ml) or a supplement dose.",
            props: [
                "type": prop("string", "water or supplement"),
                "amount_ml": prop("integer", "Water amount in ml (default 250)"),
                "supplement_name": prop("string", "Supplement name if logging supplement"),
            ],
            required: ["type"]
        ),
        tool(
            "log_body_weight",
            "Log body weight in kilograms.",
            props: ["weight_kg": prop("number", "Body weight in kg")],
            required: ["weight_kg"]
        ),
        tool(
            "save_memory",
            "Save a durable fact (goal, injury, equipment, schedule, preference) across all future chats.",
            props: [
                "category": prop("string", "goal, injury, equipment, schedule, preference, or general"),
                "content": prop("string", "Concise fact to remember"),
            ],
            required: ["category", "content"]
        ),
        tool(
            "delete_memory",
            "Forget a previously saved memory note by ID.",
            props: ["id": prop("string", "Memory UUID")],
            required: ["id"]
        ),
    ]

    private static func tool(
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

    private static func prop(_ type: String, _ description: String) -> BYOKJSONValue {
        .object(["type": .string(type), "description": .string(description)])
    }
}
