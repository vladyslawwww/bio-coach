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
        rir = takeFailure()
        let effort = takeEffort(), reserve = takeReserve()
        rir = rir ?? effort ?? reserve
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
        let isJoining = Self.beforeReps.contains(word(index)) || Self.beforeLoad.contains(word(index))
        return isJoining && [index - 1, index + 1].allSatisfy {
            !word($0).isEmpty && !Self.fillers.contains(word($0))
        }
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
        guard before.isEmpty || number(start - 1) != nil || Self.isUnit(before) else { return nil }
        clear(start ..< index + 1)
        return 0
    }

    /// RPE 8 is two reps in reserve.
    private mutating func takeEffort() -> Int? {
        guard let index = tokens.indices.first(where: { word($0) == "rpe" }) else { return nil }
        dropJoiningWord(after: index)
        guard let effort = number(index + 1) else {
            tokens[index] = .unknown
            return nil
        }
        clear(index ..< index + 2)
        return (5 ... 10).contains(effort) ? Int(exactly: 10 - effort) : nil
    }

    /// "RIR of 2" is "RIR 2".
    private mutating func dropJoiningWord(after index: Int) {
        if
            ["of", "is", "was", "at", "to", "about", "around", "okolo", "близько"].contains(word(index + 1)),
            number(index + 2) != nil
        {
            tokens.remove(at: index + 1)
        }
    }

    private mutating func takeReserve() -> Int? {
        guard let index = tokens.indices.first(where: { Self.reserve.contains(word($0)) }) else { return nil }
        dropJoiningWord(after: index)
        let start = phraseStart(before: index)
        let after = smallNumber(at: index + 1)
        // "1 or 2 in reserve" is neither.
        if
            ["or", "to", "lub", "albo", "do", "або", "чи", "до"].contains(word(start - 2)),
            number(start - 1) != nil, number(start - 3) != nil
        {
            clear(start - 3 ..< index + 1)
            return nil
        }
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
        Self.isUnit(word(index + 1))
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
