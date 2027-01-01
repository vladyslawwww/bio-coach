/// Finds what each number of a spoken set means.
///
/// A number counts only when the words around it say what it is. Every other number is left out, because a
/// wrong weight in the log is worse than saying the set again.
struct SpokenSetReading {
    private var tokens: [SpokenText.Token]
    private(set) var isWarmup = false
    private(set) var rir: Int?
    private(set) var loadKg: Double?
    private(set) var reps: Double?

    init(_ tokens: [SpokenText.Token]) {
        self.tokens = tokens
        isWarmup = takeWarmup()
        rir = takeFailure() ?? takeEffort() ?? takeReserve()
        dropSetCount()
        let isBodyweight = takeBodyweight()

        let meanings = self.tokens.indices.map { self.tokens[$0].number == nil ? nil : meaning(of: $0) }
        var loads: Set<Double> = isBodyweight ? [0] : []
        var repetitions: Set<Double> = []
        for (index, meaning) in meanings.enumerated() {
            switch meaning {
            case let .load(kilograms): loads.insert(kilograms)
            case let .reps(count): repetitions.insert(count)
            case .unclear: break
            case .name, nil: continue
            }
            clear(index ..< index + (hasUnit(index) ? 2 : 1))
        }
        // Two different answers are no answer.
        loadKg = loads.count == 1 ? loads.first : nil
        reps = repetitions.count == 1 ? repetitions.first : nil
    }

    /// The words that are left, as they were heard.
    var names: String {
        tokens.filter { !$0.word.isEmpty && !Self.fillers.contains($0.word) }.map(\.raw)
            .joined(separator: " ")
    }

    // MARK: - Numbers

    private enum Meaning {
        case load(Double)
        case reps(Double)
        case unclear
        /// Goes with the word after it, as in "45 degree leg press" or "30 seconds".
        case name
    }

    private func meaning(of index: Int) -> Meaning {
        guard let value = number(index), !isPiece(index) else { return .unclear }
        let next = word(index + 1)
        if Self.isKilograms(next) {
            return .load(value)
        }
        if Self.isPounds(next) {
            return .load(value * 0.45359237)
        }
        if Self.isRepetitions(next) {
            return .reps(value)
        }
        if number(index + 1) != nil {
            return meaningBeforeNumber(index, value)
        }
        guard next.isEmpty || Self.fillers.contains(next) else { return .name }
        if Self.beforeReps.contains(word(index - 1)) || followsLoad(index) {
            return .reps(value)
        }
        if Self.beforeLoad.contains(word(index - 1)) {
            return .load(value)
        }
        return meaningBeforeLink(index, value)
    }

    /// "For 8 80 kg" and "80 8 reps" are clear. "For 8 80" is not.
    private func meaningBeforeNumber(_ index: Int, _ value: Double) -> Meaning {
        if Self.beforeReps.contains(word(index - 1)), hasUnit(index + 1) {
            return .reps(value)
        }
        return Self.isRepetitions(word(index + 2)) && value >= 10 ? .load(value) : .unclear
    }

    /// A number explained by the one after it: "80 for 8", "8 at 80" or "80, 8 reps".
    private func meaningBeforeLink(_ index: Int, _ value: Double) -> Meaning {
        guard number(index + 2) != nil else { return .unclear }
        let link = word(index + 1)
        switch meaning(of: index + 2) {
        case .reps where Self.beforeReps.contains(link):
            // "3 by 8" is three sets of eight.
            return Self.betweenSetsAndReps.contains(link) && value <= 6 ? .unclear : .load(value)
        case .reps where link.isEmpty && hasUnit(index + 2):
            return value >= 10 ? .load(value) : .unclear
        case .load where Self.beforeLoad.contains(link):
            return .reps(value)
        default:
            return .unclear
        }
    }

    /// Part of a longer number that was written in pieces: "80. 05 kg", or 225 as "two twenty five".
    private func isPiece(_ index: Int) -> Bool {
        let raw = tokens[index].raw
        if raw.count > 1, raw.hasPrefix("0"), raw.allSatisfy(\.isNumber) {
            return true
        }
        guard let previous = number(index - 1) else { return false }
        if Self.beforeReps.contains(word(index - 2)) {
            return !hasUnit(index)
        }
        return !Self.isRepetitions(word(index + 1)) || previous < 10
    }

    /// "80 kg 8", with or without a pause.
    private func followsLoad(_ index: Int) -> Bool {
        let unit = word(index - 1).isEmpty ? index - 2 : index - 1
        return number(unit - 1) != nil && (Self.isKilograms(word(unit)) || Self.isPounds(word(unit)))
    }

    // MARK: - Whole phrases

    private mutating func takeWarmup() -> Bool {
        for index in tokens.indices {
            if word(index) == "warm", word(index + 1) == "up" {
                clear(index ..< index + 2)
                return true
            }
            if ["warmup", "rozgrzew", "розмин"].contains(where: word(index).hasPrefix) {
                clear(index ..< index + 1)
                return true
            }
        }
        return false
    }

    /// "To failure" leaves nothing in reserve. "Not to failure" says nothing about how much is left, and
    /// "close to failure" keeps its words, so it is not taken for a set.
    private mutating func takeFailure() -> Int? {
        guard
            let index = tokens.indices.first(where: {
                Self.failure.contains(word($0)) && ["to", "do", "до"].contains(word($0 - 1))
            })
        else { return nil }
        if ["not", "nie", "не"].contains(word(index - 2)) {
            clear(index - 2 ..< index + 1)
            return nil
        }
        guard !Self.almost.contains(word(index - 2)) else { return nil }
        clear(index - 1 ..< index + 1)
        return 0
    }

    /// RPE 8 is two reps in reserve.
    private mutating func takeEffort() -> Int? {
        guard
            let index = tokens.indices.first(where: { word($0) == "rpe" }),
            let effort = number(index + 1)
        else { return nil }
        clear(index ..< index + 2)
        return (5 ... 10).contains(effort) ? Int(exactly: 10 - effort) : nil
    }

    private mutating func takeReserve() -> Int? {
        guard let index = tokens.indices.first(where: { Self.reserve.contains(word($0)) }) else { return nil }
        let start = phraseStart(before: index)
        let after = smallNumber(at: index + 1)
        // The number before may be the reps of the set: "for 8 RIR 2" or "8 reps RIR 2".
        let isReps = Self.beforeReps.contains(word(start - 2))
            || (after != nil && start < index && word(index - 1) != "in")
        let before = isReps ? nil : smallNumber(at: start - 1)
        switch (before, after) {
        case let (before?, nil):
            clear(start - 1 ..< index + 1)
            return before
        case let (nil, after?):
            clear((isReps ? index : start) ..< index + 2)
            if Self.isRepetitions(word(index + 2)) {
                clear(index + 2 ..< index + 3)
            }
            return after
        case let (before?, .some) where hasUnit(index + 1):
            clear(start - 1 ..< index + 1)
            return before
        case (.some, .some):
            clear(start - 1 ..< index + 2)
            return nil
        case (nil, nil):
            clear((isReps ? index : start) ..< index + 1)
            return nil
        }
    }

    /// "3 sets of 8" logs one set of 8.
    private mutating func dropSetCount() {
        if let index = tokens.indices.first(where: { number($0) != nil && Self.isSets(word($0 + 1)) }) {
            clear(index ..< index + 2)
        }
    }

    /// Whether the set was done with nothing but bodyweight. "Bodyweight plus 20 kg" was not.
    private mutating func takeBodyweight() -> Bool {
        guard
            let index = tokens.indices.first(where: { Self.bodyweight.contains([word($0)]) || isPair($0) })
        else { return false }
        var end = index + (isPair(index) ? 2 : 1)
        let isAdded = Self.added.contains(word(end))
            || (Self.beforeLoad.contains(word(end)) && !Self.isRepetitions(word(end + 2)))
        if isAdded, number(end + 1) != nil {
            end += 1
            clear(index ..< end - 1)
            tokens[end - 1] = .load
            return false
        }
        clear(index ..< end)
        return true
    }

    // MARK: - Helpers

    private func word(_ index: Int) -> String {
        tokens.indices.contains(index) ? tokens[index].word : ""
    }

    private func number(_ index: Int) -> Double? {
        tokens.indices.contains(index) ? tokens[index].number : nil
    }

    private mutating func clear(_ range: Range<Int>) {
        range.clamped(to: tokens.indices).forEach { tokens[$0] = .pause }
    }

    private func hasUnit(_ index: Int) -> Bool {
        let next = word(index + 1)
        return Self.isKilograms(next) || Self.isPounds(next) || Self.isRepetitions(next)
    }

    private func isPair(_ index: Int) -> Bool {
        Self.bodyweight.contains([word(index), word(index + 1)])
    }

    private func smallNumber(at index: Int) -> Int? {
        number(index).flatMap { $0 <= 10 ? Int(exactly: $0) : nil }
    }

    /// Steps over "reps in" before "reserve".
    private func phraseStart(before index: Int) -> Int {
        var start = index
        while
            ["in", "and", "the", "left", "w", "в", "у"].contains(word(start - 1))
            || Self.isRepetitions(word(start - 1))
        {
            start -= 1
        }
        // "2 in reserve" is often heard as "2, and reserve".
        return word(start) == "and" && start > 0 && word(start - 1).isEmpty ? start - 1 : start
    }
}
