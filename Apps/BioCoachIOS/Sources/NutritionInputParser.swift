import Foundation

/// Validation error surfaced inline when a manual check-in field contains invalid or out-of-range text.
struct HealthCheckInValidationError: Error, Equatable, Sendable {
    let message: String
}

/// Locale-aware, range-bounded decimal parser for manual calorie and macro check-in fields.
enum NutritionInputParser {
    static let maxCaloriesKcal = 50000
    static let maxMacroGrams = 5000.0

    static func parseCalories(_ raw: String, locale: Locale) throws -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        guard
            let decimalValue = parseLocaleDecimal(trimmed, locale: locale),
            decimalValue >= 0,
            decimalValue <= Double(maxCaloriesKcal),
            decimalValue.rounded() == decimalValue
        else {
            throw HealthCheckInValidationError(
                message: "Calories must be a whole number between 0 and \(maxCaloriesKcal) kcal."
            )
        }
        return Int(decimalValue)
    }

    static func parseMacro(_ raw: String, fieldName: String, locale: Locale) throws -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        guard let decimalValue = parseLocaleDecimal(trimmed, locale: locale) else {
            throw HealthCheckInValidationError(
                message: "\(fieldName) must be a valid number between 0 and 5000 g."
            )
        }
        guard decimalValue >= 0, decimalValue <= maxMacroGrams else {
            throw HealthCheckInValidationError(
                message: "\(fieldName) must be between 0 and 5000 g."
            )
        }
        return decimalValue
    }

    private static func parseLocaleDecimal(_ text: String, locale: Locale) -> Double? {
        let decimalSep = locale.decimalSeparator ?? "."
        let separators = Set([".", ",", decimalSep.first].compactMap(\.self))
        var normalized = ""
        var seenSeparator = false
        var digitCount = 0

        for char in text {
            if char.isASCII, char.isNumber {
                normalized.append(char)
                digitCount += 1
            } else if separators.contains(char), !seenSeparator {
                seenSeparator = true
                normalized.append(".")
            } else {
                return nil
            }
        }
        guard digitCount > 0, let parsed = Double(normalized), parsed.isFinite else {
            return nil
        }
        return parsed
    }
}
