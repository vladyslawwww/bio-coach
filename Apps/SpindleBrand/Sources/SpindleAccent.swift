import SwiftUI

extension Text {
    /// Colours the first number, because that is the one that changed. The rest stays quiet, and so does a
    /// zero, because a red one reads as a fault.
    init(_ words: String, number color: Color) {
        var text = AttributedString(words)
        if let range = SpindleAccent.number(in: words), let marked = Range(range, in: text) {
            text[marked].foregroundColor = color
            text[marked].inlinePresentationIntent = .stronglyEmphasized
        }
        self.init(text)
    }
}

enum SpindleAccent {
    /// The first number with its unit: "1,750 mL", "7 h 30 min", "23:00", "100%", "3".
    static func number(in words: String) -> Range<String.Index>? {
        let units = "(?:[\\s\u{00A0}](?:mL|kcal|kg|cm|km|mg|min|g|h)\\b(?:\\s\\d+\\smin\\b)?)?"
        let range = words.range(
            of: "\\d(?:[\\d.,\u{00A0}\u{202F}]*\\d)?(?::\\d{2}|%|" + units + ")", options: .regularExpression
        )
        guard let range, words[range].contains(where: { ("1" ... "9").contains($0) }) else { return nil }
        return range
    }
}
