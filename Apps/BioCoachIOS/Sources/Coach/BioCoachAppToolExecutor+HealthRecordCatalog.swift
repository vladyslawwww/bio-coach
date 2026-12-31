import BioCoachCoach

extension BioCoachToolCatalog {
    private static let movementList: BYOKJSONValue = .object([
        "type": .string("array"),
        "items": .object(["type": .string("string")]),
    ])

    static let healthRecordTools = [
        tool(
            "get_coach_health_records",
            "Read dated biomarkers, injuries, lifestyle factors, outcomes, and reassessments.",
            props: [
                "category": prop("string", "biomarker, injury, lifestyle, outcome, or reassessment"),
                "name": prop("string", "Optional name search"),
                "limit": prop("integer", "Maximum records, default 30"),
            ]
        ),
        tool(
            "save_coach_health_record",
            "Log or edit a biomarker, injury, lifestyle event, or coaching outcome. "
                + "Record exactly the values, units and optional lab range provided by the user.",
            props: [
                "id": prop("string", "Existing record UUID for updates"),
                "category": prop("string", "biomarker, injury, lifestyle, outcome, or reassessment"),
                "name": prop("string", "Marker, injury, lifestyle factor, or recommended change"),
                "at": prop("string", "ISO timestamp or local date"),
                "value": prop(
                    "number",
                    "Observed measurement, optionally the follow-up value for an outcome"
                ),
                "unit": prop("string", "Reported unit such as mg/dL, %, or mmHg"),
                "lower_reference": prop("number", "Lower bound reported by the user's lab"),
                "upper_reference": prop("number", "Upper bound reported by the user's lab"),
                "notes": prop(
                    "string",
                    "Reported context for alcohol, nicotine, medication, other drugs, travel, or stress."
                ),
                "restricted_movements": movementList,
                "pain_triggers": movementList,
                "phase": prop("string", "Rehab phase, cycle phase, or outcome status"),
                "completed": prop("integer", "Number of times the user followed the recommendation"),
                "planned": prop("integer", "Number of opportunities to follow the recommendation"),
                "baseline_value": prop("number", "Baseline measurement for a tracked outcome"),
                "baseline_unit": prop("string", "Baseline unit as reported"),
                "review_at": prop("string", "Planned outcome review date or ISO timestamp"),
            ],
            required: ["category", "name"]
        ),
        tool(
            "delete_coach_health_record",
            "Delete a locally logged health record by UUID.",
            props: ["id": prop("string", "Record UUID from get_coach_health_records")],
            required: ["id"]
        ),
    ]
}
