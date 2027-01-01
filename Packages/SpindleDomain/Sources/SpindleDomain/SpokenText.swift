import Foundation

/// Words and numbers of a spoken sentence, in English, Polish or Ukrainian.
struct SpokenText {
    struct Token: Equatable {
        /// As the recogniser wrote it, for names shown to the user.
        let raw: String
        /// Lower case, without accents.
        let word: String
        let number: Double?

        static let pause = Self(raw: "", word: "", number: nil)
        /// Marks the next number as a weight.
        static let load = Self(raw: "", word: "at", number: nil)
    }

    var tokens: [Token]

    init(_ text: String) {
        let plain = text.replacingOccurrences(of: "[’'ʼ`]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "×", with: " x ")
        var found: [Token] = []
        // Numbers, words, and punctuation that ends a phrase.
        let pattern = #"\d+(?:[.,]\d+)?|\p{L}+|[,.;:!?](?=\s|$)"#
        var rest = plain[...]
        while let range = rest.range(of: pattern, options: .regularExpression) {
            let raw = String(rest[range])
            let word = Self.folded(raw)
            if raw.first?.isNumber == true {
                // "1,000" is a thousand, and "82,5" has a decimal comma.
                let isThousands = raw.wholeMatch(of: /\d+,\d{3}/) != nil
                let number = Double(raw.replacingOccurrences(of: ",", with: isThousands ? "" : "."))
                found.append(Token(raw: raw, word: raw, number: number))
            } else {
                found.append(raw.first?.isLetter == true ? Token(raw: raw, word: word, number: nil) : .pause)
            }
            rest = rest[range.upperBound...]
        }
        tokens = Self.joiningNumbers(found)
    }

    static func folded(_ text: String) -> String {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
    }
}
