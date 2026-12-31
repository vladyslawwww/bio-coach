import BioCoachCoach

extension BioCoachToolCatalog {
    static let recordCorrectionTools = [
        tool(
            "delete_caffeine",
            "Delete one caffeine entry using an ID from get_app_records.",
            props: ["id": prop("string", "Caffeine entry UUID")],
            required: ["id"]
        ),
        tool(
            "update_memory",
            "Correct an existing Coach memory returned by get_app_records (memory).",
            props: [
                "id": prop("string", "Memory UUID"),
                "content": prop("string", "Replacement memory text"),
                "category": prop("string", "Optional replacement category"),
            ],
            required: ["id", "content"]
        ),
        tool(
            "remove_manual_health_entry",
            "Remove manual nutrition, daily check-in, or a single body reading. Each change can be undone.",
            props: [
                "dataset": prop("string", "manual_nutrition, daily_check_in, or body_reading"),
                "id": prop("string", "Local date YYYY-MM-DD or body reading UUID"),
            ],
            required: ["dataset", "id"]
        ),
        tool(
            "edit_body_reading",
            "Correct a manual body measurement using its reading UUID from get_app_records.",
            props: [
                "id": prop("string", "Manual reading UUID"),
                "value": prop("number", "Replacement value in the reading's original unit"),
            ],
            required: ["id", "value"]
        ),
        tool(
            "list_check_ins",
            "Read pending Coach reminders, including repeating habits and IDs.",
            props: [:]
        ),
        tool(
            "cancel_check_in",
            "Cancel the pending Coach reminder.",
            props: ["id": prop("string", "Reminder UUID from list_check_ins")],
            required: ["id"]
        ),
    ]
}
