import Foundation

/// Text matching that forgives what the recogniser and different alphabets do to the same word.
enum LabelText {
    /// Lower case, without accents, with single spaces.
    static func folded(_ text: String) -> String {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .replacingOccurrences(of: "µ", with: "μ")
            .replacingOccurrences(of: "‚", with: ",")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Captured groups of every match, the whole match first. A group that took no part is empty.
    static func matches(_ pattern: String, in text: String) -> [[String]] {
        ranges(pattern, in: text).map { $0.map { $0.map { String(text[$0]) } ?? "" } }
    }

    static func ranges(_ pattern: String, in text: String) -> [[Range<String.Index>?]] {
        do {
            return try NSRegularExpression(pattern: pattern)
                .matches(in: text, range: NSRange(text.startIndex..., in: text))
                .map { match in
                    (0 ..< match.numberOfRanges).map { Range(match.range(at: $0), in: text) }
                }
        } catch {
            assertionFailure("Invalid label pattern \(pattern)")
            return []
        }
    }

    static func contains(_ pattern: String, in text: String) -> Bool {
        !ranges(pattern, in: text).isEmpty
    }
}
