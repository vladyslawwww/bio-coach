import BioCoachDomain
import Foundation

extension CoachIntakeParser {
    struct WaterParse {
        let count: Int
        let amount: Int?
        let clarification: String?
    }

    static func parseWater(
        in text: String,
        waterMention: Bool,
        bottleMention: Bool,
        waterRoutine: WaterRoutine?,
        locale: Locale
    ) -> WaterParse {
        guard waterMention || bottleMention
        else { return WaterParse(count: 0, amount: nil, clarification: nil) }
        if let amount = waterAmount(in: text, locale: locale) {
            return WaterParse(count: 0, amount: amount, clarification: nil)
        }
        if bottleMention, let count = bottleCount(in: text) {
            return waterRoutine == nil
                ? WaterParse(
                    count: 0,
                    amount: nil,
                    clarification: "What amount should I log for each bottle?"
                )
                : WaterParse(count: count, amount: nil, clarification: nil)
        }
        return WaterParse(count: 0, amount: nil, clarification: "How much water should I log?")
    }

    static func waterAmount(in text: String, locale: Locale) -> Int? {
        guard let expression = expression(
            #"([0-9]+(?:[.,][0-9]+)?)\s*(ml|millilit(?:er|re)s?|l|lit(?:er|re)s?|litr(?:o|i)|lt)\b"#
        ) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard
            let match = expression.firstMatch(in: text, range: range),
            let numberRange = Range(match.range(at: 1), in: text),
            let unitRange = Range(match.range(at: 2), in: text)
        else { return nil }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.isLenient = false
        guard let number = formatter.number(from: String(text[numberRange])) else { return nil }
        let unit = String(text[unitRange])
        let multiplier = unit == "l" || unit == "lt" || unit.hasPrefix("lit") ? 1000.0 : 1.0
        let millilitres = number.doubleValue * multiplier
        guard millilitres > 0, millilitres <= 20000 else { return nil }
        return Int(millilitres.rounded())
    }

    static func bottleCount(in text: String) -> Int? {
        guard let expression = expression(
            #"\b(one|two|three|four|five|uno|una|due|tre|quattro|cinque|[0-9]+)"# +
                #"\s+(?:water\s+)?(?:bottle|bottles|borraccia|borracce)\b"#
        ) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard
            let match = expression.firstMatch(in: text, range: range),
            let valueRange = Range(match.range(at: 1), in: text)
        else { return nil }
        let token = String(text[valueRange])
        let words = [
            "one": 1,
            "uno": 1,
            "una": 1,
            "two": 2,
            "due": 2,
            "three": 3,
            "tre": 3,
            "four": 4,
            "quattro": 4,
            "five": 5,
            "cinque": 5,
        ]
        let count = words[token] ?? Int(token)
        guard let count, (1 ... 20).contains(count) else { return nil }
        return count
    }
}
