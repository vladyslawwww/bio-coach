import SpindleClew
import SpindleDomain

extension SpindleToolCatalog {
    static let foodTools = [
        tool(
            "get_food",
            "Find a food by name or barcode, with measured numbers: foods saved here, a table of 3,300 loose "
                + "foods, and Open Food Facts for a barcode. Names work in English, Polish and Ukrainian.",
            props: [
                "query": prop("string", "One food by its plain name, e.g. rice cooked"),
                "barcode": prop("string", "Digits of a barcode. Only these are sent to Open Food Facts."),
            ]
        ),
        tool(
            "get_food_log",
            "Read what was eaten, with entry IDs, day totals and daily goals.",
            props: [
                "date": prop("string", "Last local day, YYYY-MM-DD. Defaults to today."),
                "days": prop("integer", "Days to read, 1 to 31. Defaults to 1. Over 3 gives totals only."),
            ]
        ),
        tool(
            "log_food",
            "Log one meal. Every item is saved, or none. Undo takes back the whole meal.",
            props: [
                "eaten_at": prop("string", "Local YYYY-MM-DD or YYYY-MM-DDTHH:mm. Defaults to now."),
                "items": foodItems("Foods eaten, each with its amount"),
            ],
            required: ["items"]
        ),
        tool(
            "cook_dish",
            "Save or update a home-cooked dish from its ingredients. Nothing is logged as eaten: log a plate "
                + "with log_food and its food_id.",
            props: [
                "food_id": prop("string", "Optional existing dish UUID from get_food or cook_dish to update"),
                "name": prop("string", "Name of the dish"),
                "ingredients": foodItems("Everything that went in, raw weights"),
                "cooked_weight_g": prop("number", "Weight of the finished dish without the pan"),
                "weight_confirmed": prop(
                    "boolean", "True only after the user confirmed a weight that was questioned"
                ),
            ],
            required: ["name", "ingredients", "cooked_weight_g"]
        ),
        tool(
            "change_food",
            "Rename, correct or delete a saved food or dish using its food_id. Send only what changes, and "
                + "source with new numbers. Past entries keep their logged numbers.",
            props: [
                "food_id": prop("string", "Saved food or dish UUID"),
                "name": prop("string", "New name for the saved food or dish"),
                "delete": prop("boolean", "True to delete the saved food or dish"),
            ]
            .merging(newFoodFields
                .filter { !["name", "unit", "brand", "barcode"].contains($0.key) })
            { own, _ in
                own
            },
            required: ["food_id"]
        ),
        tool(
            "change_food_entry",
            "Correct or delete one logged food using its entry_id from get_food_log.",
            props: [
                "entry_id": prop("string", "Entry UUID"),
                "amount": prop("number", "New amount in the entry's own unit"),
                "eaten_at": prop("string", "New local YYYY-MM-DD or YYYY-MM-DDTHH:mm"),
                "delete": prop("boolean", "True to delete the entry"),
            ],
            required: ["entry_id"]
        ),
    ]

    private static func foodItems(_ description: String) -> BYOKJSONValue {
        .object([
            "type": .string("array"),
            "description": .string(description),
            "items": .object([
                "type": .string("object"),
                "properties": .object(knownFoodFields.merging(newFoodFields) { known, _ in known }),
                "required": .array([.string("amount")]),
            ]),
        ])
    }

    private static let knownFoodFields = [
        "food_id": prop("string", "From get_food. Leave out the fields below when you have it."),
        "amount": prop("number", "How much, in the food's unit (g, ml or servings)"),
        "amount_margin_percent": prop(
            "number", "Needed when the amount was not weighed or stated: how far off it could be, e.g. 25"
        ),
    ]

    private static let newFoodFields = [
        "name": prop("string", "Name of a food that get_food does not have"),
        "source": prop(
            "string",
            "pack for numbers printed on it or given by the user, estimate for your own"
        ),
        "unit": prop("string", "g, ml or serving. Defaults to g."),
        "energy_kcal": prop("number", "For 100 g, 100 ml or one serving, like the next four fields"),
        "protein_g": prop("number", "Protein"),
        "carbs_g": prop("number", "Carbohydrates without fibre, as on EU packs"),
        "fat_g": prop("number", "Fat"),
        "alcohol_g": prop("number", "Alcohol, for an estimate of a drink or dish that has it"),
        "nutrients": .object([
            "type": .string("array"),
            "description": .string("Only those you know. Names and units: " + Nutrient.allCases.map {
                "\($0.rawValue) \($0.unit.rawValue)"
            }.joined(separator: ", ")),
            "items": .object([
                "type": .string("object"),
                "properties": .object(["name": prop("string", "Name"), "amount": prop("number", "Amount")]),
                "required": .array([.string("name"), .string("amount")]),
            ]),
        ]),
        "margin_percent": prop(
            "number",
            "Needed for an estimate: how far off the numbers could be, 5 or more"
        ),
        "brand": prop("string", "Brand printed on the pack"),
        "barcode": prop("string", "Barcode printed on the pack, so that it scans next time"),
    ]
}
