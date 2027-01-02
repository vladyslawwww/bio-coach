import Foundation

/// Finds catalog exercises by what people call them: gym shorthand, Polish, Ukrainian, other word forms and
/// typos.
/// Stored sets keep using `ExerciseCatalog.match`, so a new name here never changes what an old set means.
enum ExerciseNames {
    /// How well a query fits a name. Lower is better.
    struct Fit: Comparable {
        /// How far the typed words are from the name's own words.
        let cost: Int
        let unmatchedNameWords: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            // mutant-equivalent: equal fits are interchangeable, and sorting compares them with == first.
            (lhs.cost, lhs.unmatchedNameWords) < (rhs.cost, rhs.unmatchedNameWords)
        }
    }

    /// A word of a query.
    struct Typed {
        let text: String
        /// Spelled like a word of some name or like its opposite, so it is not a typo of another word.
        let isKnown: Bool
        /// Still being typed, so it may be the start of a word. A spoken "ham" is not "hammer".
        let mayBeUnfinished: Bool

        init(_ text: String) {
            self.text = text
            mayBeUnfinished = true
            isKnown = knownWords.contains(text) || knownWords.contains { isSameWord(text, $0) }
        }

        /// A recogniser spells every word right, so "external" is never a typo of "internal".
        init(spoken text: String) {
            self.text = text
            mayBeUnfinished = false
            isKnown = true
        }
    }

    /// Best fit of a query to any name of an exercise, or nil when a word of the query fits none of them.
    /// Typos and other word endings count only when `loosely` is set.
    static func fit(_ query: [Typed], to exercise: ExerciseDefinition, loosely: Bool) -> Fit? {
        names(of: exercise).compactMap { fit(query, to: $0, loosely: loosely) }.min()
    }

    /// Fit of a query whose words come from several names of one exercise, as in "wznosy hantli bokiem" from
    /// "Wznosy bokiem" and "Unoszenie hantli bokiem".
    static func fitAcrossNames(_ query: [Typed], to exercise: ExerciseDefinition) -> Fit? {
        let all = names(of: exercise).joined().reduce(into: [String]()) { words, word in
            if !words.contains(word) {
                words.append(word)
            }
        }
        return fit(query, to: all, loosely: true)
    }

    /// Whether the query is one of the exercise's names in full.
    static func isName(_ query: [String], of exercise: ExerciseDefinition) -> Bool {
        names(of: exercise).contains(query)
    }

    /// Whether the query covers every word of one of the exercise's own names, not one of a similar exercise.
    static func fullyNames(_ exercise: ExerciseDefinition, _ query: [Typed], loosely: Bool) -> Bool {
        let own = ([exercise.name] + (spoken[exercise.id] ?? [])).map(words)
        return own.contains { fit(query, to: $0, loosely: loosely)?.unmatchedNameWords == 0 }
    }

    private static func names(of exercise: ExerciseDefinition) -> [[String]] {
        wordsByID[exercise.id, default: [words(exercise.name)]]
    }

    static func fit(_ query: [Typed], to name: [String], loosely: Bool) -> Fit? {
        var remaining = name
        var total = 0
        for word in query {
            let costs = remaining.indices.compactMap { index in
                cost(of: word, for: remaining[index], loosely: loosely).map { (index: index, cost: $0) }
            }
            guard let best = costs.min(by: { $0.cost < $1.cost }) else { return nil }
            remaining.remove(at: best.index)
            total += best.cost
        }
        return query.isEmpty ? nil : Fit(cost: total, unmatchedNameWords: remaining.count)
    }

    /// How many letters were misread where the text contains the label's words in order, side by side. Nil
    /// when it does not. Words of five letters or more may have one misread letter each.
    static func misreadLetters(of label: [String], in text: [String]) -> Int? {
        guard !label.isEmpty, label.count <= text.count else { return nil }
        return (0 ... text.count - label.count).compactMap { start in
            var total = 0
            for (word, found) in zip(label, text[start...]) where word != found {
                guard min(found.count, word.count) >= 5, editDistance(Array(found), Array(word)) <= 1 else {
                    return nil
                }
                total += 1
            }
            return total
        }.min()
    }

    /// Lower case words without accents or joining words, with DB and BB in full.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !joiningWords.contains($0) }
            .map { abbreviations[$0] ?? $0 }
    }

    private static let abbreviations = ["db": "dumbbell", "bb": "barbell"]

    private static let joiningWords: Set = [
        "the", "a", "on", "with", "of", "na", "w", "z", "ze", "do", "za", "у", "в", "з", "із", "зі", "на",
        "до", "за", "і",
    ]

    /// 0 for the same word, 1 for its start while typing, more for a typo or another ending. Nil for another
    /// word.
    private static func cost(of query: Typed, for word: String, loosely: Bool) -> Int? {
        let typed = query.text
        if typed == word {
            return 0
        }
        if query.mayBeUnfinished, typed.count >= 2, word.hasPrefix(typed) {
            return 1
        }
        // "Ups", "rows", "flyes" and "flies" are too short for the rules below.
        if
            loosely, typed.count >= 3,
            typed == word + "s" || typed == word + "es"
            || (word.hasSuffix("y") && typed == String(word.dropLast()) + "ies")
        {
            return 2
        }
        if loosely, !query.isKnown, let edits = typos(in: typed, of: word) {
            return edits * 2
        }
        return loosely && isSameWord(typed, word) ? 5 : nil
    }

    /// How many letters are wrong, or nil when that makes it another word.
    private static func typos(in typed: String, of word: String) -> Int? {
        guard typed.count >= 3, abs(typed.count - word.count) <= 2 else { return nil }
        let longest = max(typed.count, word.count)
        let edits = editDistance(Array(typed), Array(word))
        // One letter makes another word of a short one, so "hack" is not "back". A swap is still a typo.
        let allowed = longest >= 8 ? 2 : longest >= 5 || typed.sorted() == word.sorted() ? 1 : 0
        return edits <= allowed ? edits : nil
    }

    /// Whether two words differ only in their ending.
    private static func isSameWord(_ one: String, _ other: String) -> Bool {
        let prefix = one.commonPrefix(with: other).count
        guard prefix >= 4 else { return false }
        return (4 ... prefix).contains { stem in
            endings.contains(String(one.dropFirst(stem))) && endings.contains(String(other.dropFirst(stem)))
        }
    }

    /// Every word of a name. Opposite movements differ by a letter or two, as in "згинання" and "розгинання",
    /// so a word spelled right never counts as a typo. The last ones have no exercise yet.
    private static let knownWords = Set(wordsByID.values.joined().joined()).union([
        "abduction", "adduction", "abductor", "adductor", "odwodzenie", "przywodzenie", "zginanie",
        "відведення", "приведення", "зведення", "розведення", "згинання", "розгинання",
    ])

    /// Plurals and cases, as in przysiadu, przysiadów and присідань. Accents are already folded.
    private static let endings: Set = [
        "", "s", "es", "a", "e", "i", "o", "u", "y", "ow", "om", "em", "ie", "ia", "iu",
        "а", "е", "и", "і", "о", "у", "ю", "я", "ь", "еи", "ів", "ам", "ом", "ою", "ею", "ах",
        "ня", "ям", "ями", "ами", "ях", "ach", "ami",
    ]

    /// Insertions, deletions, replacements and swaps of neighbouring letters.
    private static func editDistance(_ left: [Character], _ right: [Character]) -> Int {
        var beforeLast: [Int] = []
        var last = Array(0 ... right.count)
        for row in left.indices {
            var current = [row + 1]
            for column in right.indices {
                let replaced = last[column] + (left[row] == right[column] ? 0 : 1)
                var best = min(replaced, last[column + 1] + 1, current[column] + 1)
                if
                    row > 0, column > 0, left[row] == right[column - 1], left[row - 1] == right[column]
                {
                    best = min(best, beforeLast[column - 1] + 1)
                }
                current.append(best)
            }
            (beforeLast, last) = (last, current)
        }
        return last[right.count]
    }

    private static let wordsByID: [String: [[String]]] = Dictionary(
        ExerciseCatalog.all.map { ($0.id, allNames(of: $0).map(words)) },
        uniquingKeysWith: { first, _ in first }
    )

    private static func allNames(of exercise: ExerciseDefinition) -> [String] {
        [exercise.name] + (spoken[exercise.id] ?? []) + (nearest[exercise.id] ?? [])
    }
}
