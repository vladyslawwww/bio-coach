import Foundation

extension CoachIntakeParser {
    static func containsAny(_ text: String, values: [String]) -> Bool {
        values.contains { text.contains($0) }
    }

    static func containsConfiguredName(_ name: String, in text: String, locale: Locale) -> Bool {
        let normalizedName = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let escapedName = NSRegularExpression.escapedPattern(for: normalizedName)
        guard let matcher = expression("(?<![[:alnum:]])\(escapedName)(?![[:alnum:]])") else { return false }
        return matcher.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func containsPotentialSupplementAction(in text: String) -> Bool {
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

    static func expression(_ pattern: String) -> NSRegularExpression? {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            return nil
        }
    }
}
