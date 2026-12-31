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
            !containsLongNumber(query), !containsFullDate(query)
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

    /// Phone and record numbers have no place in a public topic search. Plain year ranges do.
    private static func containsLongNumber(_ text: String) -> Bool {
        text.matches(of: /\d(?:[\s().\/\-\u{2010}-\u{2015}]*\d){7,}/).contains { match in
            !match.output.split { !$0.isNumber }.allSatisfy(isYear)
        }
    }

    /// A day, month and year together usually means a birth or appointment date.
    private static func containsFullDate(_ text: String) -> Bool {
        let yearLast = text.matches(of: /\b(\d{1,2})[.\/\-](\d{1,2})[.\/\-]\d{4}\b/)
            + text.matches(of: /\b(\d{1,2})[.\/](\d{1,2})[.\/]\d{2}\b/)
        let yearFirst = text.matches(of: /\b\d{4}[.\/\-](\d{1,2})[.\/\-](\d{1,2})\b/)
        return (yearLast + yearFirst).contains { match in
            guard let first = Int(match.output.1), let second = Int(match.output.2) else { return false }
            return 1 ... 12 ~= min(first, second) && 1 ... 31 ~= max(first, second)
        }
    }

    private static func isYear(_ digits: Substring) -> Bool {
        digits.count == 4 && (Int(digits).map { (1900 ... 2099).contains($0) } ?? false)
    }
}
