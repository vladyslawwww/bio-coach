import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let healthAndMemoryWriteTools: [BYOKToolDefinition] = [
        tool(
            "schedule_session",
            "Schedule a gym, walk, or recovery block (syncs to Apple Calendar when authorized).",
            props: [
                "kind": prop("string", "gym, walk, or standingBreak"),
                "date": prop("string", "YYYY-MM-DD"),
                "hour": prop("integer", "Start hour 0-23"),
                "minute": prop("integer", "Start minute 0-59 (default 0)"),
                "duration_minutes": prop("integer", "Duration in minutes (default 45)"),
                "title": prop("string", "Session title, e.g. Upper Body A"),
                "location": prop("string", "Optional gym or meeting location"),
                "notes": prop("string", "Optional session notes"),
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
            "Log today's subjective mood, energy, stress (1-5), and optional context tags.",
            props: [
                "mood": prop("integer", "Mood 1-5"),
                "energy": prop("integer", "Energy 1-5"),
                "stress": prop("integer", "Stress 1-5 (1 calm, 5 high)"),
                "tags": .object([
                    "type": .string("array"),
                    "description": .string("Optional tags like Great Sleep, Sore, Wired"),
                    "items": .object(["type": .string("string")]),
                ]),
            ],
            required: ["mood", "energy", "stress"]
        ),
        tool(
            "log_wellness",
            "Log water bottles, any beverage with hydration factor, or a supplement dose.",
            props: [
                "type": prop("string", "water or supplement"),
                "bottles": prop("integer", "Optional bottle count using configured bottle size"),
                "amount_ml": prop("integer", "Drink amount in ml"),
                "beverage_kind": prop("string", "water, sparkling, electrolytes, tea, coffee, or milk"),
                "supplement_name": prop("string", "Supplement name if logging supplement"),
            ],
            required: ["type"]
        ),
        tool(
            "configure_water_goal",
            "Configure the user's water bottle size (mL) and daily bottle goal.",
            props: [
                "bottle_ml": prop("integer", "Bottle size in mL (e.g. 750)"),
                "daily_bottles": prop("integer", "Daily target number of bottles (e.g. 2)"),
            ],
            required: ["bottle_ml", "daily_bottles"]
        ),
        tool(
            "log_caffeine",
            "Log caffeine intake with milligrams, source, and timestamp.",
            props: [
                "milligrams": prop("integer", "Caffeine amount in mg. Omit for a source estimate."),
                "source": prop(
                    "string",
                    "espresso, doubleEspresso, dripCoffee, v60Filter, coldBrew, matcha, tea, "
                        + "energyDrink, preWorkout, custom"
                ),
                "serving_ml": prop("integer", "Serving volume in mL. V60 uses 6 g of coffee per 100 mL."),
                "custom_source": prop("string", "Custom source label when source is custom"),
                "logged_at": prop("string", "Optional ISO-8601 timestamp or HH:MM local time"),
                "notes": prop("string", "Optional short note"),
            ],
            required: ["source"]
        ),
        tool(
            "configure_caffeine_limits",
            "Set daily caffeine cap (mg) and sleep-protective cutoff hour (0-23).",
            props: [
                "daily_limit_mg": prop("integer", "Daily caffeine cap in mg (e.g. 300)"),
                "cutoff_hour": prop("integer", "Local cutoff hour 0-23 (e.g. 14 for 2 PM)"),
            ]
        ),
        tool(
            "manage_supplement_stack",
            "Add/update/delete items in the timed supplement stack, or log all due supplements.",
            props: [
                "action": prop("string", "upsert, delete, or take_all_due"),
                "name": prop("string", "Supplement name"),
                "amount": prop("string", "Dose amount e.g. 5"),
                "unit": prop("string", "Unit e.g. g, mg, IU"),
                "timing_slot": prop("string", "morning, withMeal, preWorkout, or evening"),
                "brand": prop("string", "Brand exactly as printed"),
                "ingredients": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "description": .string("Ingredients with amounts and units per serving as printed"),
                ]),
                "notes": prop("string", "Optional note"),
            ],
            required: ["action"]
        ),
        tool(
            "log_body_weight",
            "Log body composition and circumference. BMI uses weight and height.",
            props: Dictionary(uniqueKeysWithValues: BodyMeasurementKind.allCases.map { kind in
                (kind.coachField, prop("number", "\(kind.displayName) in \(kind.unit)"))
            }).merging([
                "tape_method": prop(
                    "string",
                    "Optional navy_men or navy_women estimate instead of entered body fat"
                ),
            ]) { current, _ in current }
        ),
        tool(
            "log_nutrition",
            "Log or update manual calories and macros for a local calendar day.",
            props: [
                "date": prop("string", "Local date YYYY-MM-DD. Defaults to today."),
                "is_partial_day": prop(
                    "boolean",
                    "True if the totals are incomplete; excludes the day from averages."
                ),
                "calories": prop("integer", "Daily calories in kcal"),
                "protein_g": prop("number", "Protein in grams"),
                "carbs_g": prop("number", "Carbohydrates in grams"),
                "fat_g": prop("number", "Fat in grams"),
            ]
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
}
