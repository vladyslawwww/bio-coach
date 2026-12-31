import Foundation

/// Keeps model-written web searches about public topics before they leave the device.
public enum PublicSearchQuery {
    public static let maximumLength = 120

    /// Returns a trimmed query, or nil when it is empty, too long, or contains personal details.
    public static func prepare(_ raw: String, personalTerms: [String]) -> String? {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !query.isEmpty, query.count <= maximumLength,
            PrivacyRedactor().redact(query) == query,
            !containsLongNumber(query)
        else { return nil }
        let words = Set(tokens(query))
        let isPersonal = personalTerms.contains { term in
            let termWords = tokens(term)
            return !termWords.isEmpty && termWords.allSatisfy(words.contains)
        }
        return isPersonal ? nil : query
    }

    private static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    /// Phone and record numbers have no place in a public topic search. Year ranges do.
    private static func containsLongNumber(_ text: String) -> Bool {
        text.matches(of: /\d(?:[\s().\/\-\u{2010}-\u{2015}]*\d){7,}/).contains { match in
            let groups = match.output.split { !$0.isNumber }
            let digits = groups.filter { !isYear($0) }.reduce(0) { $0 + $1.count }
            return digits >= 6
        }
    }

    private static func isYear(_ digits: Substring) -> Bool {
        digits.count == 4 && (Int(digits).map { (1900 ... 2099).contains($0) } ?? false)
    }
}
