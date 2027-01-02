public import Foundation
public import SpindleDomain

/// Checks the food Clew wants to log. A wrong number here would look like a fact in the log.
public struct ClewFood: Equatable, Sendable {
    /// Something Clew can correct and send again.
    public struct Problem: Error, Equatable {
        public let message: String

        public init(message: String) {
            self.message = message
        }
    }

    public let food: Food
    public let entry: FoodEntry

    private static let largestMeal = 30
    /// Far above anyone's plate or bottle, so what exceeds them is a slip in units or digits.
    private static let largestAmount = 5000.0
    private static let mostServings = 20.0
    private static let mostEnergy = 10000.0

    /// Reads `items`: known foods by `food_id`, and new ones with their own numbers.
    public static func items(
        _ json: BYOKJSONValue?,
        loggedAt: Date,
        known: (UUID) -> Food?
    ) throws -> [Self] {
        guard let rows = json?.arrayValue, !rows.isEmpty, rows.count <= largestMeal else {
            throw Problem(message: "Send 1 to \(largestMeal) items.")
        }
        return try rows.map { row in
            let fields = row.objectValue ?? [:]
            let food = try knownFood(fields, in: known) ?? ClewFoodFacts(fields).food()
            guard let amount = fields["amount"]?.doubleValue, amount > 0 else {
                throw Problem(message: "\(food.name) needs an amount above 0 in \(food.unit.clewName).")
            }
            let margin = try margin(fields["amount_margin_percent"], of: "amount_margin_percent")
            return try Self(food: food, entry: possible(food.name) {
                try FoodEntry(food: food, amount: amount, loggedAt: loggedAt, estimateMargin: margin)
            })
        }
    }

    /// The entry with a new amount, a new time, or both.
    public static func correct(
        _ entry: FoodEntry, amount: BYOKJSONValue?, loggedAt: Date?
    ) throws -> FoodEntry {
        guard let amount, amount != .null else {
            return try entry.changing(amount: entry.amount, loggedAt: loggedAt ?? entry.loggedAt)
        }
        guard let amount = amount.doubleValue, amount > 0 else {
            throw Problem(message: "The amount must be a number above 0.")
        }
        return try possible(entry.foodName) {
            try entry.changing(amount: amount, loggedAt: loggedAt ?? entry.loggedAt)
        }
    }

    /// Existing home-cooked dish ID for `cook_dish`, or `nil` when saving a new dish.
    public static func dishToUpdate(_ rawID: BYOKJSONValue?, in foods: [Food]) throws -> UUID? {
        guard let rawID, rawID != .null else { return nil }
        guard
            let id = rawID.stringValue.flatMap(UUID.init(uuidString:)),
            let existing = foods.first(where: { $0.id == id })
        else { throw Problem(message: "No saved food has that ID. Read get_food first.") }
        guard existing.origin == .cooked else {
            throw Problem(message: "Only a home-cooked dish can be updated with cook_dish.")
        }
        return id
    }

    /// Renames a saved food or dish, keeping its ID, numbers, portions, barcodes and origin.
    public static func rename(_ food: Food, name: BYOKJSONValue?) throws -> Food {
        guard let raw = name?.stringValue else {
            throw Problem(message: "Send a new name or delete: true.")
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120 else {
            throw Problem(message: "Keep a food's name between 1 and 120 characters.")
        }
        return try Food(
            id: food.id,
            name: trimmed,
            brand: food.brand,
            barcodes: food.barcodes,
            unit: food.unit,
            facts: food.facts,
            portions: food.portions,
            origin: food.origin,
            estimateMargin: food.estimateMargin
        )
    }

    /// Whether `delete` asks for it. Anything but true or false is refused, not ignored.
    public static func isDeletion(_ json: BYOKJSONValue?) throws -> Bool {
        guard let json, json != .null else { return false }
        guard let answer = json.boolValue else {
            throw Problem(message: "delete must be true or false.")
        }
        return answer
    }

    private static func possible(_ name: String, _ make: () throws -> FoodEntry) throws -> FoodEntry {
        let problem = Problem(message: "The amount of \(name) is more than anyone eats. Check its unit.")
        do {
            let entry = try make()
            let limit = entry.unit == .servings ? mostServings : largestAmount
            guard entry.amount <= limit, entry.facts.energyKcal <= mostEnergy else { throw problem }
            return entry
        } catch is DomainValidationError {
            throw problem
        }
    }

    private static func knownFood(
        _ fields: [String: BYOKJSONValue],
        in known: (UUID) -> Food?
    ) throws -> Food? {
        guard let text = fields["food_id"]?.stringValue else { return nil }
        guard let food = UUID(uuidString: text).flatMap(known) else {
            throw Problem(message: "No food has the ID \(text). Use an ID that get_food returned.")
        }
        return food
    }

    /// A share from a percentage, or `nil` when none was given.
    static func margin(_ json: BYOKJSONValue?, of field: String) throws -> Double? {
        guard let json, json != .null else { return nil }
        guard let percent = json.doubleValue, (1 ... 100).contains(percent) else {
            throw Problem(message: "\(field) must be from 1 to 100.")
        }
        return percent / 100
    }

    /// Gregorian calendar in the user's local time zone, for ISO dates and day keys.
    static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// When it was eaten: now, a day at the present time of day, or a day and time. Never in the future.
    public static func time(_ json: BYOKJSONValue?, now: Date, calendar: Calendar) throws -> Date {
        guard let json, json != .null else { return now }
        guard let text = json.stringValue else { throw unreadable }
        let gregorian = gregorian(in: calendar.timeZone)
        // A zone in the text would shift the meal, perhaps to another day.
        let format = /20\d\d-\d\d-\d\d(?:[T ]\d\d:\d\d(?::\d\d)?)?/
        guard text.wholeMatch(of: format.asciiOnlyDigits()) != nil else { throw unreadable }
        let numbers = text.split { !$0.isNumber }.compactMap { Int($0) }
        if numbers.count == 3 {
            let day = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2])
            guard day.isValidDate(in: gregorian), let start = gregorian.date(from: day) else {
                throw unreadable
            }
            if gregorian.isDate(start, inSameDayAs: now) {
                return now
            }
            let clock = gregorian.dateComponents([.hour, .minute], from: now)
            var atClock = day
            atClock.hour = clock.hour
            atClock.minute = clock.minute
            // A date-only lookup must still work when the current clock time fell in a past DST gap.
            var noon = day
            noon.hour = 12
            noon.minute = 0
            let chosen = atClock.isValidDate(in: gregorian) ? atClock : noon
            guard let date = gregorian.date(from: chosen), date <= now else { throw unreadable }
            return date
        }
        let parts = DateComponents(
            year: numbers[0],
            month: numbers[1],
            day: numbers[2],
            hour: numbers[3],
            minute: numbers[4],
            second: numbers.count == 6 ? numbers[5] : 0
        )
        guard parts.isValidDate(in: gregorian), let date = gregorian.date(from: parts), date <= now else {
            throw unreadable
        }
        return date
    }

    private static let unreadable = Problem(
        message: "Give the local time as YYYY-MM-DD or YYYY-MM-DDTHH:mm without a time zone, now or earlier."
    )
}

extension FoodUnit {
    var clewName: String {
        switch self {
        case .grams: "g"
        case .milliliters: "ml"
        case .servings: "serving"
        }
    }

    init?(clewName: String) {
        guard let unit = [Self.grams, .milliliters, .servings].first(where: { $0.clewName == clewName })
        else {
            return nil
        }
        self = unit
    }
}
