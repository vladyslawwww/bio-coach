/// Takes the parts of a set out of the sentence one by one, the most explicit first.
struct SpokenSetReading {
    private var tokens: [SpokenText.Token]

    init(_ tokens: [SpokenText.Token]) {
        self.tokens = tokens
    }

    // MARK: - Explicit parts

    mutating func takeWarmup() -> Bool {
        for index in tokens.indices {
            let word = tokens[index].word
            if word == "warm", index + 1 < tokens.count, tokens[index + 1].word == "up" {
                clear(index ..< index + 2)
                return true
            }
            if ["warmup", "rozgrzew", "розмин"].contains(where: word.hasPrefix) {
                clear(index ..< index + 1)
                return true
            }
        }
        return false
    }

    mutating func takeReserve() -> Int? {
        if let index = tokens.firstIndex(where: { ["failure", "upadku", "відмови"].contains($0.word) }) {
            clear(max(0, index - 1) ..< index + 1)
            return 0
        }
        guard let index = tokens.firstIndex(where: { Self.reserve.contains($0.word) }) else { return nil }
        if let next = smallNumber(at: index + 1), !isCounted(index + 1) {
            clear(phraseStart(before: index) ..< index + 2)
            return next
        }
        let start = phraseStart(before: index)
        guard let number = smallNumber(at: start - 1) else {
            clear(start ..< index + 1)
            return nil
        }
        clear(start - 1 ..< index + 1)
        return number
    }

    /// "3 sets of 8" logs one set of 8.
    mutating func dropSetCount() {
        if let index = tokens.indices.dropLast().first(where: {
            tokens[$0].number != nil && Self.hasPrefix(tokens[$0 + 1].word, in: Self.sets)
        }) {
            clear(index ..< index + 2)
        }
    }

    mutating func takeLoad() -> Double? {
        if let index = tokens.indices.first(where: { isBodyweight(at: $0) }) {
            clear(index ..< index + (tokens[index].word == "bodyweight" ? 1 : 2))
            return 0
        }
        return takeNumber { Self.hasPrefix($0, in: Self.kilograms) }
            ?? takeNumber { Self.hasPrefix($0, in: Self.pounds) }.map { $0 * 0.45359237 }
    }

    mutating func takeReps() -> Double? {
        takeNumber { Self.hasPrefix($0, in: Self.repetitions) }
    }

    // MARK: - Bare numbers

    /// Places numbers said without a unit. More numbers than places means the sentence is unclear.
    mutating func takeRest(load: Double?, reps: Double?) -> (load: Double?, reps: Double?) {
        let bare = tokens.indices.filter { tokens[$0].number != nil }
        defer { bare.forEach { clear($0 ..< $0 + 1) } }
        func value(_ index: Int) -> Double? {
            tokens[index].number
        }
        func follows(_ index: Int, _ words: Set<String>) -> Bool {
            index > 0 && words.contains(tokens[index - 1].word)
        }
        switch (load, reps, bare.count) {
        case (nil, nil, 1):
            let only = bare[0]
            return follows(only, Self.beforeLoad) ? (value(only), nil)
                : (nil, follows(only, Self.beforeReps) ? value(only) : nil)
        case (nil, nil, 2):
            let (first, second) = (bare[0], bare[1])
            if follows(second, Self.beforeLoad) {
                return (value(second), value(first))
            }
            // "3 x 8" is three sets of eight, or eight reps with 3 kg.
            let mayBeSets = follows(second, ["x"]) && (value(first) ?? 0) <= 6
            return (mayBeSets ? nil : value(first), value(second))
        case (.some, nil, 1...):
            let marked = bare.filter { follows($0, Self.beforeReps) }
            let index = marked.count == 1 ? marked[0] : bare.count == 1 ? bare[0] : nil
            return (load, index.flatMap(value))
        case (nil, .some, 1):
            return (value(bare[0]), reps)
        default:
            return (load, reps)
        }
    }

    var names: String {
        tokens.filter { !$0.word.isEmpty && !Self.fillers.contains($0.word) }.map(\.raw)
            .joined(separator: " ")
    }

    // MARK: - Helpers

    private mutating func clear(_ range: Range<Int>) {
        range.clamped(to: tokens.indices).forEach { tokens[$0] = .pause }
    }

    /// The only number followed by a word like this. Two different ones are unclear.
    private mutating func takeNumber(before isUnit: (String) -> Bool) -> Double? {
        let found = tokens.indices.dropLast()
            .filter { tokens[$0].number != nil && isUnit(tokens[$0 + 1].word) }
        let values = Set(found.compactMap { tokens[$0].number })
        found.forEach { clear($0 ..< $0 + 2) }
        return values.count == 1 ? values.first : nil
    }

    private func smallNumber(at index: Int) -> Int? {
        guard
            tokens.indices.contains(index), let number = tokens[index].number,
            number <= 10 else { return nil }
        return Int(exactly: number)
    }

    /// Whether a unit follows the number, so it belongs to the load or the reps.
    private func isCounted(_ index: Int) -> Bool {
        index + 1 < tokens.count
            && Self.hasPrefix(tokens[index + 1].word, in: Self.repetitions + Self.kilograms + Self.pounds)
    }

    /// Steps over "reps in" before "reserve".
    private func phraseStart(before index: Int) -> Int {
        var start = index
        while
            start > 0, ["in", "and", "the", "left", "w", "в", "у"].contains(tokens[start - 1].word)
            || Self.hasPrefix(tokens[start - 1].word, in: Self.repetitions)
        {
            start -= 1
        }
        // "2 in reserve" is often heard as "2, and reserve".
        return start > 0 && tokens[start].word == "and" && tokens[start - 1] == .pause ? start - 1 : start
    }

    private func isBodyweight(at index: Int) -> Bool {
        let next = index + 1 < tokens.count ? tokens[index + 1].word : ""
        switch tokens[index].word {
        case "bodyweight": return true
        case "body": return next == "weight"
        case "bez": return next == "obciazenia" || next == "ciezaru"
        case "без": return next == "ваги"
        default: return false
        }
    }

    private static func hasPrefix(_ word: String, in prefixes: [String]) -> Bool {
        // Short forms must match whole: "rep" is not the start of "reply".
        prefixes.contains { $0.count <= 4 ? word == $0 : word.hasPrefix($0) }
    }
}
