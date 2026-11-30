public import BioCoachDomain
public import Foundation

public struct CoachIntakeParseResult: Equatable, Sendable {
    public let handled: Bool
    public let waterBottleCount: Int
    public let customWaterAmountMillilitres: Int?
    public let supplementScheduleID: UUID?
    public let loggedAt: Date
    public let clarification: String?
    public let dateNeedsClarification: Bool

    public init(
        handled: Bool,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        loggedAt: Date,
        clarification: String?,
        dateNeedsClarification: Bool = false
    ) {
        self.handled = handled
        self.waterBottleCount = waterBottleCount
        self.customWaterAmountMillilitres = customWaterAmountMillilitres
        self.supplementScheduleID = supplementScheduleID
        self.loggedAt = loggedAt
        self.clarification = clarification
        self.dateNeedsClarification = dateNeedsClarification
    }
}

/// Parses only explicit local intake reports. It does not infer or recommend amounts.
public enum CoachIntakeParser {
    private struct IntakeContext {
        let text: String
        let waterMention: Bool
        let bottleMention: Bool
        let supplementMention: Bool
        let scheduleMention: Bool
        let waterRoutine: WaterRoutine?
        let supplementSchedule: SupplementSchedule?
        let locale: Locale
        let now: Date

        var isHandled: Bool {
            waterMention || bottleMention || supplementMention || scheduleMention
        }
    }

    private struct WaterParse {
        let count: Int
        let amount: Int?
        let clarification: String?
    }

    public static func parse(
        _ message: String,
        waterRoutine: WaterRoutine?,
        supplementSchedule: SupplementSchedule?,
        locale: Locale = .current,
        now: Date
    ) -> CoachIntakeParseResult {
        let normalized = message.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let mentionsSchedule = supplementSchedule.map {
            containsConfiguredName($0.name, in: normalized, locale: locale)
        } ?? false
        let supplementMention = containsAny(normalized, values: ["supplement", "integratore", "integratori"])
            || containsPotentialSupplementAction(in: normalized)
        let context = IntakeContext(
            text: normalized,
            waterMention: containsAny(normalized, values: ["water", "acqua"]),
            bottleMention: containsAny(normalized, values: ["bottle", "bottles", "borraccia", "borracce"]),
            supplementMention: supplementMention,
            scheduleMention: mentionsSchedule,
            waterRoutine: waterRoutine,
            supplementSchedule: supplementSchedule,
            locale: locale,
            now: now
        )
        return context.isHandled ? parseHandledMessage(context) : unhandledResult(at: now)
    }

    private static func unhandledResult(at now: Date) -> CoachIntakeParseResult {
        CoachIntakeParseResult(
            handled: false,
            waterBottleCount: 0,
            customWaterAmountMillilitres: nil,
            supplementScheduleID: nil,
            loggedAt: now,
            clarification: nil
        )
    }

    private static func parseHandledMessage(_ context: IntakeContext) -> CoachIntakeParseResult {
        var questions: [String] = []
        let dateResult = parsedDate(in: context.text, locale: context.locale, now: context.now)
        if dateResult.needsClarification {
            questions.append("Which date should I use?")
        }

        let water = parseWater(
            in: context.text,
            waterMention: context.waterMention,
            bottleMention: context.bottleMention,
            waterRoutine: context.waterRoutine,
            locale: context.locale
        )
        if let clarification = water.clarification {
            questions.append(clarification)
        }
        let scheduleID = parsedSupplementID(
            wasNamed: context.scheduleMention,
            wasMentioned: context.supplementMention,
            schedule: context.supplementSchedule
        )
        if scheduleID.needsClarification {
            questions.append("Which scheduled supplement did you take?")
        }

        return CoachIntakeParseResult(
            handled: true,
            waterBottleCount: water.count,
            customWaterAmountMillilitres: water.amount,
            supplementScheduleID: scheduleID.id,
            loggedAt: dateResult.date,
            clarification: questions.isEmpty ? nil : questions.joined(separator: " "),
            dateNeedsClarification: dateResult.needsClarification
        )
    }

    private static func parseWater(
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

    private static func parsedSupplementID(
        wasNamed: Bool,
        wasMentioned: Bool,
        schedule: SupplementSchedule?
    ) -> (id: UUID?, needsClarification: Bool) {
        if wasNamed {
            return (schedule?.id, schedule == nil)
        }
        return (nil, wasMentioned)
    }

    private static func waterAmount(in text: String, locale: Locale) -> Int? {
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

    private static func bottleCount(in text: String) -> Int? {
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

    private static func parsedDate(
        in text: String,
        locale: Locale,
        now: Date
    ) -> (date: Date, needsClarification: Bool) {
        let calendar = Calendar(identifier: .gregorian)
        if text.contains("yesterday") || text.contains("ieri") || text.contains("last night") {
            return (calendar.date(byAdding: .day, value: -1, to: now) ?? now, false)
        }
        if text.contains("today") || text.contains("oggi") {
            return (now, false)
        }
        if text.contains("tomorrow") || text.contains("domani") {
            return (calendar.date(byAdding: .day, value: 1, to: now) ?? now, false)
        }
        let hasDateCue = text.contains(" on ") || text.contains(" il ") || text.contains("last ") || text
            .contains("next ")
        guard hasDateCue else { return (now, false) }
        guard let range = text.range(
            of: #"\b(?:[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}|[0-9]{1,4}[./-][0-9]{1,2}[./-][0-9]{2,4})\b"#,
            options: .regularExpression
        ) else {
            return (now, true)
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = .current
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        if String(text[range]).count == 10, String(text[range]).contains("-") {
            formatter.dateFormat = "yyyy-MM-dd"
        }
        guard let date = formatter.date(from: String(text[range])) else { return (now, true) }
        return (date, false)
    }

    private static func containsAny(_ text: String, values: [String]) -> Bool {
        values.contains { text.contains($0) }
    }

    private static func containsConfiguredName(_ name: String, in text: String, locale: Locale) -> Bool {
        let normalizedName = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let escapedName = NSRegularExpression.escapedPattern(for: normalizedName)
        guard let matcher = expression("(?<![[:alnum:]])\(escapedName)(?![[:alnum:]])") else { return false }
        return matcher.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func containsPotentialSupplementAction(in text: String) -> Bool {
        let pattern = #"\b(?:took|take|assunto|assunta)\s+(?:my|the|a|an)?\s*([[:alpha:]]+)"#
        guard let matcher = expression(pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        guard
            let match = matcher.firstMatch(in: text, range: range),
            let itemRange = Range(match.range(at: 1), in: text)
        else { return false }
        let nonSupplementItems = ["break", "rest", "walk", "nap", "time", "day", "moment"]
        return !nonSupplementItems.contains(String(text[itemRange]))
    }

    private static func expression(_ pattern: String) -> NSRegularExpression? {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            return nil
        }
    }
}
