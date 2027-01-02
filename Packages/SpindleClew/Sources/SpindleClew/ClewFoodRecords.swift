public import Foundation
public import SpindleDomain

/// Foods and the log as Clew reads them. Unknown nutrients are left out, never sent as zero. Every word costs
/// the user tokens, so vitamins and minerals come only with a day's totals. The log itself keeps them all.
public extension ClewFood {
    private static let labelNutrients: Set<Nutrient> = [.saturates, .sugars, .fiber, .salt]

    static func record(of food: Food) -> BYOKJSONValue {
        var row = numbers(food.facts)
        let printed = food.facts.nutrients.filter { labelNutrients.contains($0.key) }
        for (nutrient, amount) in printed {
            row[key(nutrient)] = rounded(amount)
        }
        row["food_id"] = .string(food.id.uuidString)
        row["name"] = .string(food.name)
        row["brand"] = food.brand.map { .string($0) }
        row["numbers_for"] = .string("\(Int(food.unit.basis)) \(food.unit.clewName)")
        row["source"] = .string(food.origin.rawValue)
        row["margin_percent"] = percent(food.estimateMargin)
        if !food.portions.isEmpty {
            row["portions"] = .array(food.portions.map {
                .object(["name": .string($0.name), food.unit.clewName: rounded($0.amount)])
            })
        }
        return .object(row)
    }

    static func record(of entry: FoodEntry, timeZone: TimeZone) -> BYOKJSONValue {
        var row = numbers(entry.facts)
        row["entry_id"] = .string(entry.id.uuidString)
        row["food_id"] = .string(entry.foodID.uuidString)
        row["name"] = .string(entry.foodName)
        row["amount"] = .string("\(format(entry.amount)) \(entry.unit.clewName)")
        row["eaten_at"] = .string(entry.loggedAt.formatted(
            Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()
                .dateTimeSeparator(.standard).time(includingFractionalSeconds: false)
        ))
        row["margin_percent"] = percent(entry.estimateMargin)
        return .object(row)
    }

    /// A day's totals. A nutrient known for only some foods says so.
    static func record(of totals: FoodTotals, day: String) -> BYOKJSONValue {
        .object([
            "date": .string(day),
            "foods_logged": .number(Double(totals.entryCount)),
            "energy_kcal": rounded(totals.energyKcal),
            "energy_could_be_off_by_kcal": rounded(totals.energyMarginKcal),
            "protein_g": rounded(totals.proteinGrams),
            "carbs_g": rounded(totals.carbsGrams),
            "fat_g": rounded(totals.fatGrams),
            "nutrients": .object(totals.nutrients.reduce(into: [:]) { rows, item in
                rows[key(item.key)] = .object([
                    "at_least": rounded(item.value.amount),
                    "known_for_foods": .number(Double(item.value.knownEntries)),
                ])
            }),
        ])
    }

    /// Local days to read for `get_food_log`, newest first, with Gregorian `YYYY-MM-DD` keys.
    static func logDays(
        date: BYOKJSONValue?,
        days: BYOKJSONValue?,
        now: Date,
        calendar: Calendar
    ) throws -> [(date: Date, label: String)] {
        let last = try time(date, now: now, calendar: calendar)
        let count = min(max(days?.intValue ?? 1, 1), 31)
        let iso = gregorian(in: calendar.timeZone)
        return (0 ..< count).compactMap { offset in
            guard let day = iso.date(byAdding: .day, value: -offset, to: last) else { return nil }
            return (day, DailyHealthSnapshot.dayIdentifier(for: day, calendar: iso))
        }
    }

    /// Records a food write, omitting undo metadata when the write changed nothing.
    static func actionRecord(
        toolName: String,
        title: String,
        detail: String,
        isEmptyChange: Bool,
        undoPayload: String?
    ) -> ClewToolActionRecord {
        ClewToolActionRecord(
            toolName: toolName,
            title: title,
            detail: detail,
            isMutation: !isEmptyChange,
            undoPayload: isEmptyChange ? nil : undoPayload
        )
    }

    private static func numbers(_ facts: FoodFacts) -> [String: BYOKJSONValue] {
        [
            "energy_kcal": rounded(facts.energyKcal),
            "protein_g": rounded(facts.proteinGrams),
            "carbs_g": rounded(facts.carbsGrams),
            "fat_g": rounded(facts.fatGrams),
        ]
    }

    private static func key(_ nutrient: Nutrient) -> String {
        "\(nutrient.rawValue)_\(nutrient.unit.rawValue)"
    }

    private static func percent(_ share: Double?) -> BYOKJSONValue? {
        share.map { .number(($0 * 100).rounded()) }
    }

    private static func rounded(_ value: Double) -> BYOKJSONValue {
        .number((value * 100).rounded() / 100)
    }

    private static func format(_ value: Double) -> String {
        value
            .formatted(.number.grouping(.never).precision(.fractionLength(0 ... 1))
                .locale(.init(identifier: "en")))
    }
}
