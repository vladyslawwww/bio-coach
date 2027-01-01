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
            do {
                return try Self(food: food, entry: FoodEntry(
                    food: food,
                    amount: amount,
                    loggedAt: loggedAt,
                    estimateMargin: margin(fields["amount_margin_percent"], of: "amount_margin_percent")
                ))
            } catch is DomainValidationError {
                throw Problem(message: "The amount of \(food.name) is not possible.")
            }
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

    /// When it was eaten: now, a day at the present time of day, or a day and time. Never in the future.
    public static func time(_ text: String?, now: Date, calendar: Calendar) throws -> Date {
        guard let text, !text.isEmpty else { return now }
        let numbers = text.split { !$0.isNumber }.compactMap { Int($0) }
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        guard numbers.count == 3 || numbers.count >= 5 else { throw unreadable }
        let parts = DateComponents(
            year: numbers[0],
            month: numbers[1],
            day: numbers[2],
            hour: numbers.count == 3 ? clock.hour : numbers[3],
            minute: numbers.count == 3 ? clock.minute : numbers[4]
        )
        guard parts.isValidDate(in: calendar), let date = calendar.date(from: parts), date <= now else {
            throw unreadable
        }
        return date
    }

    private static let unreadable = Problem(
        message: "Give the local time as YYYY-MM-DD or YYYY-MM-DDTHH:mm, now or earlier."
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
