/// Deterministic SplitMix64 PRNG so property tests are 100% reproducible across runs and CI.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    public mutating func nextDouble(in range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }

    public mutating func nextBool() -> Bool {
        Bool.random(using: &self)
    }
}

/// Failure payload emitted when a property invariant breaks, including the exact seed and minimal input.
public struct PropertyFailure<Input: Sendable>: Error, CustomStringConvertible, Sendable {
    public let label: String
    public let seed: UInt64
    public let trial: Int
    public let shrinkSteps: Int
    public let failingInput: Input

    public var description: String {
        """
        Property '\(label)' failed on trial \(trial) (seed: \(seed), shrunk in \(shrinkSteps) steps).
        Minimal failing input: \(failingInput)
        """
    }
}

/// Runs a deterministic Hypothesis-style property check with optional counterexample shrinking.
public func checkProperty<Input: Sendable>(
    _ label: String,
    trials: Int = 120,
    seed: UInt64 = 0xB10C_0AC4,
    generate: (inout SeededGenerator) -> Input,
    shrink: (Input) -> [Input] = { _ in [] },
    predicate: (Input) throws -> Bool
) throws {
    var rng = SeededGenerator(seed: seed)
    for trial in 0 ..< max(1, trials) {
        let sample = generate(&rng)
        if try !predicate(sample) {
            var minimal = sample
            var steps = 0
            var improved = true
            while improved, steps < 32 {
                improved = false
                for candidate in shrink(minimal) where try !predicate(candidate) {
                    minimal = candidate
                    steps += 1
                    improved = true
                    break
                }
            }
            throw PropertyFailure(
                label: label,
                seed: seed,
                trial: trial,
                shrinkSteps: steps,
                failingInput: minimal
            )
        }
    }
}

/// Standard integer shrinker moving counterexamples monotonically toward zero.
public func shrinkInt(_ value: Int) -> [Int] {
    guard value != 0 else {
        return []
    }
    var candidates = [0]
    let half = value / 2
    if half != value, half != 0 {
        candidates.append(half)
    }
    let towardZero = value > 0 ? value - 1 : value + 1
    if towardZero != half, towardZero != 0 {
        candidates.append(towardZero)
    }
    return candidates
}
