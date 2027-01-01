import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
    private static let stringList: BYOKJSONValue = .object([
        "type": .string("array"),
        "items": .object(["type": .string("string")]),
    ])

    static let gymTools = [
        tool(
            "get_gym_profiles",
            "Read gyms, equipment, machine settings, saved exercises, and this month's cost per visit.",
            props: [:]
        ),
        tool(
            "save_gym_profile",
            "Create or update a gym. Stable IDs are returned by get_gym_profiles.",
            props: [
                "id": prop("string", "Existing gym ID for updates"),
                "name": prop("string", "Gym name"),
                "equipment": stringList,
                "smallest_plate_kg": prop("number", "Smallest available plate in kg"),
                "make_default": prop("boolean", "Use this gym for new workouts"),
            ],
            required: ["name"]
        ),
        tool(
            "save_gym_machine",
            "Create or update a machine at a gym, including settings identified in a user-supplied photo.",
            props: [
                "gym_id": prop("string", "Gym ID from get_gym_profiles"),
                "id": prop("string", "Existing machine ID for updates"),
                "name": prop("string", "Machine name, including model if known"),
                "description": prop("string", "Optional label or location within the gym"),
                "exercise": prop("string", "Main exercise performed on this machine"),
                "other_exercises": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "description": .string(
                        "Other exercises the machine is used for. Replaces the saved list. Omit to keep it."
                    ),
                ]),
                "exercise_id": prop("string", "Saved exercise ID for this machine"),
                "movement": prop("string", "lowerBody, hipHinge, push, pull, or trunk"),
                "settings": .object([
                    "type": .string("object"),
                    "additionalProperties": .object(["type": .string("string")]),
                    "description": .string("Settings such as seat height or lever position. Omit unknowns."),
                ]),
                "load_increment_kg": prop("number", "Minimum load adjustment in kg"),
                "cable_ratio": prop("number", "Cable resistance ratio, if known"),
            ],
            required: ["gym_id", "name", "exercise", "movement"]
        ),
        tool(
            "save_gym_exercise",
            "Save an exercise definition. Use visible equipment from photos.",
            props: [
                "id": prop("string", "Existing exercise ID for updates"),
                "name": prop("string", "Exercise name"),
                "category": prop("string", "bodyweight, freeWeight, machine, or resistanceBand"),
                "primary_muscle": prop(
                    "string",
                    "Primary muscle, one of: "
                        + MuscleGroup.allCases.map(\.displayName).joined(separator: ", ")
                ),
                "secondary_muscles": stringList,
                "equipment": stringList,
                "cues": stringList,
                "movement": prop("string", "lowerBody, hipHinge, push, pull, or trunk"),
                "load_increment_kg": prop("number", "Load incrementation in kg"),
            ],
            required: ["name", "category", "primary_muscle", "movement"]
        ),
        tool(
            "delete_gym_record",
            "Remove a gym, machine, or saved exercise definition. Logged set history retains its identity.",
            props: [
                "kind": prop("string", "gym, machine, or exercise"),
                "id": prop("string", "Record ID from get_gym_profiles"),
                "gym_id": prop("string", "Parent gym ID for a machine"),
            ],
            required: ["kind", "id"]
        ),
        tool(
            "get_gym_substitutions",
            "Find saved exercises and named machines matching a movement at a specific gym.",
            props: [
                "gym_id": prop("string", "Gym ID, defaults to configured gym"),
                "movement": prop("string", "lowerBody, hipHinge, push, pull, or trunk"),
                "exercise": prop("string", "Original exercise name"),
                "unavailable_machine_id": prop("string", "Machine to exclude from results"),
            ],
            required: ["movement"]
        ),
    ]
}
