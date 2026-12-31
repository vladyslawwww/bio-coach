import BioCoachCoach

extension BioCoachToolCatalog {
    static let nutritionGoalTools = [
        tool(
            "get_nutrition_targets",
            "Read daily calorie and macro goals and today's effective targets.",
            props: [:]
        ),
        tool(
            "set_daily_nutrition_goals",
            "Set daily calorie and macro goals. Omitted macros keep their target; null clears it.",
            props: [
                "calories_kcal": prop("integer", "Daily kilocalories"),
                "protein_g": prop("number", "Daily protein in grams"),
                "carbs_g": optionalMacro("Daily carbohydrates in grams, or null to clear"),
                "fat_g": optionalMacro("Daily fat in grams, or null to clear"),
            ],
            required: ["calories_kcal", "protein_g"]
        ),
    ]

    private static func optionalMacro(_ description: String) -> BYOKJSONValue {
        .object(["type": .array([.string("number"), .string("null")]), "description": .string(description)])
    }

    static let nutritionSettingsTool = tool(
        "set_nutrition_targets",
        "Set or clear weekly nutrition totals. Daily bounds default to one seventh of weekly totals.",
        props: [
            "week_start": prop("string", "Local date YYYY-MM-DD. Defaults to the start of this week."),
            "weekly_calories": prop("integer", "Total weekly kcal."),
            "weekly_protein_g": prop("number", "Total weekly protein in grams."),
            "minimum_daily_calories": prop("integer", "Minimum daily kcal."),
            "maximum_daily_calories": prop("integer", "Maximum daily kcal."),
            "minimum_daily_protein_g": prop("number", "Minimum daily protein in grams."),
            "maximum_daily_protein_g": prop("number", "Maximum daily protein in grams."),
            "clear": prop("boolean", "Clear the existing weekly agreement."),
        ]
    )
}
