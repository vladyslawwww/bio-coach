import Foundation

/// Finds catalog exercises by what people call them: gym shorthand, Polish, Ukrainian, other word forms and
/// typos.
/// Stored sets keep using `ExerciseCatalog.match`, so a new name here never changes what an old set means.
enum ExerciseNames {
    /// How well a query fits a name. Lower is better.
    struct Fit: Comparable {
        let looseWords: Int
        let unmatchedNameWords: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            (lhs.looseWords, lhs.unmatchedNameWords) < (rhs.looseWords, rhs.unmatchedNameWords)
        }
    }

    /// Best fit of a query to any name of an exercise, or nil when a word of the query fits none of them.
    static func fit(_ query: [String], to exercise: ExerciseDefinition) -> Fit? {
        wordsByID[exercise.id, default: [words(exercise.name)]].compactMap { fit(query, to: $0) }.min()
    }

    static func fit(_ query: [String], to name: [String]) -> Fit? {
        var remaining = name
        var loose = 0
        for word in query {
            if let exact = remaining.firstIndex(of: word) {
                remaining.remove(at: exact)
            } else if let near = remaining.firstIndex(where: { isSameWord(word, $0) }) {
                remaining.remove(at: near)
                loose += 1
            } else {
                return nil
            }
        }
        return query.isEmpty ? nil : Fit(looseWords: loose, unmatchedNameWords: remaining.count)
    }

    /// Whether printed text contains every word of a label. Each word must match whole, apart from one
    /// misread letter.
    static func names(_ label: [String], in text: [String]) -> Bool {
        !label.isEmpty && label.allSatisfy { word in
            text.contains { found in
                found == word
                    || min(found.count, word.count) >= 5 && editDistance(Array(found), Array(word)) <= 1
            }
        }
    }

    /// Lower case words without accents or joining words.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !joiningWords.contains($0) }
    }

    private static let joiningWords: Set = [
        "the", "a", "on", "with", "of", "na", "w", "z", "ze", "do", "za", "у", "в", "з", "із", "на", "до",
        "за",
        "і",
    ]

    /// The start of a word while typing, another ending of it, or a small typo.
    private static func isSameWord(_ typed: String, _ word: String) -> Bool {
        if typed.count >= 2, word.hasPrefix(typed) {
            return true
        }
        let shared = typed.commonPrefix(with: word).count
        let longest = max(typed.count, word.count)
        if shared >= 4, longest - shared <= 3 {
            return true
        }
        guard typed.count >= 4, abs(typed.count - word.count) <= 2 else { return false }
        return editDistance(Array(typed), Array(word)) <= (longest >= 8 ? 2 : 1)
    }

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
        ExerciseCatalog.all.map { ($0.id, ([$0.name] + (spoken[$0.id] ?? [])).map(words)) },
        uniquingKeysWith: { first, _ in first }
    )
}
