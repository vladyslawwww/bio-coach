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
        /// A symbol or phrase whose meaning for the numbers around it is not known.
        static let unknown = Self(raw: "", word: "?", number: nil)
        /// Marks the next number as a weight.
        static let load = Self(raw: "", word: "at", number: nil)
    }

    var tokens: [Token]

    init(_ text: String) {
        let plain = text.replacingOccurrences(of: "[’'ʼ`]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "×", with: " x ")
            .replacingOccurrences(of: "°", with: " degree ")
            .replacingOccurrences(of: #"(?<=\s|^)\+(?=\s?\d)"#, with: " plus ", options: .regularExpression)
            // The recogniser writes "eighty pounds" as "£80".
            .replacingOccurrences(
                of: #"£\s?(\d+(?:[.,]\d+)*)"#, with: "$1 pounds", options: .regularExpression
            )
        var found: [Token] = []
        // Numbers, words, punctuation that ends a phrase, and symbols that belong to a number: "80%", "-20".
        let pattern = #"\d+(?:[.,]\d+)?|\p{L}+|[,.;:!?](?=\s|$)"#
            + #"|[-–—−/~](?=\s?\d)|[+*=<>\p{Sc}#&.,:](?=\d)|[%‰\p{Sc}*/+=<>]"#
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
                // "Bench - 80 kg" and "80 kg - 8 reps" only pause. "1 - 2" and "pull up - 20 kg" mean more.
                let isSpaced = rest[range.upperBound...].first?.isWhitespace == true
                let afterNumber = found.last?.number != nil
                let isDash = isSpaced && !afterNumber && ("–—".contains(raw)
                    || "-−".contains(raw) && SpokenSetReading.isUnit(found.last?.word ?? ""))
                let isPause = isDash
                    || ",.;:!?".contains(raw) && (rest[range.upperBound...].first?.isNumber != true)
                found.append(
                    raw.first?.isLetter == true
                        ? Token(raw: raw, word: word, number: nil) : isPause ? .pause : .unknown
                )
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
