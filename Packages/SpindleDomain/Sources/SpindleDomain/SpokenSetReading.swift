/// Finds what each number of a spoken set means.
///
/// The numbers count only when everything from the first to the last of them has a known shape, such as "80
/// kg
/// for 8 reps". Otherwise they are all left out, because a wrong weight in the log is worse than saying the
/// set again.
struct SpokenSetReading {
    private(set) var tokens: [SpokenText.Token]
    private(set) var isWarmup = false
    private(set) var rir: Int?
    private(set) var loadKg: Double?
    private(set) var reps: Double?

    init(_ tokens: [SpokenText.Token]) {
        self.tokens = tokens
        isWarmup = takeWarmup()
        let isBodyweight = takeBodyweight()
        let cues = [takeFailure(), takeEffort(), takeReserve()].compactMap(\.self)
        // "RPE 9, 3 in reserve" says two different things.
        rir = Set(cues).count == 1 ? cues.first : nil
        dropSetCount()
        let shape = SpokenSetShape(self.tokens)
        let numbers = shape.numbers(isBodyweight: isBodyweight)
        for index in shape.numberIndices {
            // "80 kg razy 8" leaves no exercise called "razy".
            let start = Self.isRepetitions(word(index - 1)) ? index - 1 : index
            clear(start ..< index + (Self.isUnit(word(index + 1)) ? 2 : 1))
        }
        loadKg = isBodyweight && numbers.load == nil ? 0 : numbers.load
        if isBodyweight, numbers.load != nil {
            loadKg = nil
        }
        reps = numbers.reps
    }

    /// The words that are left, as they were heard.
    var names: String {
        tokens.indices
            .filter { !tokens[$0].raw.isEmpty && (!Self.fillers.contains(word($0)) || joinsName($0)) }
            .map { tokens[$0].raw }
            .joined(separator: " ")
    }

    /// "Na" in "wyciskanie na ławce".
    private func joinsName(_ index: Int) -> Bool {
        let isJoining = Self.beforeReps.union(Self.beforeLoad).union(Self.range).contains(word(index))
        return isJoining && [index - 1, index + 1].allSatisfy {
            !word($0).isEmpty && !Self.fillers.contains(word($0))
        }
    }

    // MARK: - Whole phrases

    private mutating func takeWarmup() -> Bool {
        for index in tokens.indices {
            let end: Int
            if word(index) == "warm", word(index + 1) == "up" {
                end = index + 2
            } else if ["warmup", "rozgrzew", "розмин"].contains(where: word(index).hasPrefix) {
                end = index + 1
            } else {
                continue
            }
            // "After the warm-up" is the set that follows it.
            let lead = ["a", "the", "my"].contains(word(index - 1)) ? index - 2 : index - 1
            let after = ["after", "po", "після"].contains(word(lead)) ? lead : nil
            if let other = after ?? negationStart(before: index) {
                clear(other ..< end)
                return false
            }
            clear(index ..< end)
            return true
        }
        return false
    }

    /// "To failure" leaves nothing in reserve when only the set comes before it. "Not quite to failure" and
    /// "2 to failure" do not say that.
    private mutating func takeFailure() -> Int? {
        guard
            let index = tokens.indices.first(where: {
                Self.failure.contains(word($0)) && ["to", "do", "до"].contains(word($0 - 1))
            })
        else { return nil }
        let start = ["all", "az", "аж"].contains(word(index - 2)) ? index - 2 : index - 1
        let before = word(start - 1)
        if number(start - 1) != nil, !Self.beforeReps.contains(word(start - 2)) {
            clear(start - 1 ..< index + 1)
            return nil
        }
        if ["not", "nie", "не"].contains(before) {
            clear(start - 1 ..< index + 1)
            return nil
        }
        // "80 for 8, 2 reps to failure" left two.
        if Self.isRepetitions(before), number(start - 2) != nil, statesReps(before: start - 2) {
            clear(start - 2 ..< index + 1)
            return nil
        }
        guard before.isEmpty || number(start - 1) != nil || Self.isUnit(before) else { return nil }
        clear(start ..< index + 1)
        return 0
    }

    /// Whether the reps were said before this number: "for 8", "8 reps", or a second number after the load.
    private func statesReps(before index: Int) -> Bool {
        let earlier = (0 ..< index).filter { number($0) != nil }
        return earlier.count > 1 || earlier.contains {
            Self.isRepetitions(word($0 + 1)) || Self.beforeReps.contains(word($0 - 1))
        }
    }

    /// RPE 8 is two reps in reserve.
    private mutating func takeEffort() -> Int? {
        guard let index = tokens.indices.first(where: { word($0) == "rpe" }) else { return nil }
        dropJoiningWord(after: index)
        guard let effort = number(index + 1) else {
            tokens[index] = .unknown
            return nil
        }
        // "RPE 8-9" is neither.
        let isBetween = isRange(from: index + 1)
        let negated = negationStart(before: index)
        clear((negated ?? index) ..< index + (isBetween ? 4 : 2))
        guard negated == nil, !isBetween else { return nil }
        return (5 ... 10).contains(effort) ? Int(exactly: 10 - effort) : nil
    }

    /// "RIR of 2" and "RIR: 2" are "RIR 2".
    private mutating func dropJoiningWord(after index: Int) {
        let joining = ["of", "is", "was", "at", "to", "about", "around", "okolo", "близько"]
        if
            index + 1 < tokens.count,
            joining.contains(word(index + 1)) || word(index + 1).isEmpty,
            number(index + 2) != nil
        {
            tokens.remove(at: index + 1)
        }
    }

    private mutating func takeReserve() -> Int? {
        guard let index = tokens.indices.first(where: { Self.reserve.contains(word($0)) }) else { return nil }
        let start = phraseStart(before: index)
        // "1 or 2 in reserve" is neither.
        if isRange(from: start - 3) {
            clear((negationStart(before: start - 3) ?? start - 3) ..< index + 1)
            return nil
        }
        // The number before may be the reps of the set: "for 8 RIR 2".
        let isBeforeReps = Self.beforeReps.contains(word(start - 2))
        let before = isBeforeReps ? nil : number(start - 1)
        dropJoiningWord(after: index)
        let after = number(index + 1)
        // So is "RIR 1-2".
        if isRange(from: index + 1) {
            clear((negationStart(before: start) ?? start) ..< index + 4)
            return nil
        }
        let afterEnd = index + (Self.isRepetitions(word(index + 2)) ? 3 : 2)
        switch (before, after) {
        case let (before?, nil):
            let head = negationStart(before: start - 1)
            clear((head ?? start - 1) ..< index + 1)
            return head == nil ? validRIR(before) : nil
        case let (nil, after?):
            let head = negationStart(before: start)
            clear((head ?? start) ..< afterEnd)
            return head == nil ? validRIR(after) : nil
        // "2 RIR 8 reps", but "8 RIR 2 reps" and "1 RIR 2 reps" may have them either way round.
        case let (before?, after?) where hasUnit(index + 1) && before < after && after > 5:
            let head = negationStart(before: start - 1)
            clear((head ?? start - 1) ..< index + 1)
            return head == nil ? validRIR(before) : nil
        case (.some, .some):
            clear(start - 1 ..< index + (hasUnit(index + 1) ? 3 : 2))
            return nil
        case (nil, nil):
            clear((negationStart(before: start) ?? start) ..< index + 1)
            return nil
        }
    }

    /// "3 sets of 8" logs one set of 8, and "set 3" is which set it was.
    private mutating func dropSetCount() {
        let named = tokens.indices.first { index in
            Self.isSets(word(index)) && number(index - 1) == nil && !Self.isUnit(word(index + 2))
                && number(index + 1).map { $0 <= 10 } == true
        }
        if let named {
            // "Set 1 of 3" says how many there are.
            let hasTotal = ["of", "z", "ze", "з", "із"].contains(word(named + 2)) && number(named + 3) != nil
            clear(named ..< named + (hasTotal ? 4 : 2))
        }
        // "8 set 3" is eight in the third set, or one set of three.
        if
            let index = tokens.indices.first(where: {
                number($0 - 1) != nil && number($0 + 1) != nil
                    && ["set", "seria", "підхід", "сет"].contains(word($0))
            })
        {
            clear(index - 1 ..< index + 2)
            return
        }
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
        // "Bodyweight minus 20" is less than that, also after a pause.
        let next = word(end).isEmpty ? end + 1 : end
        return !(["minus", "мінус", "?"].contains(word(next)) && number(next + 1) != nil)
    }

    // MARK: - Helpers

    /// "1 or 2" or "1-2", where the hyphen is a symbol.
    private func isRange(from index: Int) -> Bool {
        number(index) != nil && number(index + 2) != nil
            && (word(index + 1) == SpokenText.Token.unknown.word || Self.range.contains(word(index + 1)))
    }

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
        Self.isUnit(word(index + 1))
    }

    private func isPair(_ index: Int) -> Bool {
        Self.bodyweight.contains([word(index), word(index + 1)])
    }

    private func validRIR(_ value: Double) -> Int? {
        (0 ... 10).contains(value) ? Int(exactly: value) : nil
    }

    /// Where a negation before `index` begins: "not a warm-up", "nie rozgrzewka", "not 2 in reserve".
    private func negationStart(before index: Int) -> Int? {
        var cursor = index - 1
        while cursor >= 0 {
            let current = word(cursor)
            if Self.negations.contains(current) {
                return cursor
            }
            guard !current.isEmpty, Self.negationBridges.contains(current) else { return nil }
            cursor -= 1
        }
        return nil
    }

    /// Steps over "reps in" before "reserve", but leaves explicitly counted "8 reps" before "RIR" alone.
    private func phraseStart(before index: Int) -> Int {
        var start = index
        while
            ["in", "and", "the", "left", "w", "в", "у"].contains(word(start - 1))
            || (start < index && Self.isRepetitions(word(start - 1)))
        {
            start -= 1
        }
        // "2 in reserve" is often heard as "2, and reserve".
        return word(start) == "and" && start > 0 && word(start - 1).isEmpty ? start - 1 : start
    }
}
