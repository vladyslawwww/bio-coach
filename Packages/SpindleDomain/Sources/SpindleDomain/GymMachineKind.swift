/// A common type of gym machine and the exercises people do on it.
public struct GymMachineKind: Equatable, Sendable {
    public let name: String
    /// Main exercise first.
    public let exerciseNames: [String]
    /// The name fits machines for different exercises, so only the user knows which one this is.
    public let isOneOfSeveral: Bool
    public let movement: TrainingCoverageGroup
    let labels: [[String]]

    init(
        _ name: String,
        _ movement: TrainingCoverageGroup,
        exercises: [String],
        alsoCalled: [String] = [],
        isOneOfSeveral: Bool = false
    ) {
        self.name = name
        self.movement = movement
        exerciseNames = exercises
        self.isOneOfSeveral = isOneOfSeveral
        labels = ([name] + alsoCalled).map(ExerciseNames.words)
    }

    /// The machine in a name the user gave, such as "Old leg press by the door".
    public static func named(_ name: String) -> Self? {
        match(ExerciseNames.words(name), alone: false)
    }

    /// Whether its own name covers many exercises, which placards list one by one.
    var isStation: Bool {
        exerciseNames.count > 2
    }

    private struct Fit {
        let kind: GymMachineKind
        let length: Int
        let misread: Int

        var rank: (Int, Int) {
            (length, -misread)
        }
    }

    /// The kind whose label covers the most words with the fewest misread letters. Nil when two kinds fit
    /// equally well: "Hip aduction" is one letter from both opposites.
    static func match(_ words: [String], alone: Bool) -> Self? {
        let fits = all.flatMap { kind in
            kind.labels.filter { !alone || $0.count == words.count }.compactMap { label in
                ExerciseNames.misreadLetters(of: label, in: words)
                    .map { Fit(kind: kind, length: label.count, misread: $0) }
            }
        }
        guard let best = fits.max(by: { $0.rank < $1.rank }) else { return nil }
        return fits.allSatisfy { $0.rank != best.rank || $0.kind == best.kind } ? best.kind : nil
    }

    /// A machine maker printed on the placard.
    public static func maker(in lines: [String]) -> String? {
        let words = lines.map(ExerciseNames.words)
        return makers.first { maker in
            let label = ExerciseNames.words(maker)
            return words.contains { ExerciseNames.misreadLetters(of: label, in: $0) != nil }
        }
    }

    static let makers = [
        "Technogym", "Life Fitness", "Hammer Strength", "Matrix", "Precor", "Cybex", "Nautilus", "Gym80",
        "Panatta", "Atlantis", "Arsenal Strength", "Prime Fitness", "Star Trac", "Hoist", "Body-Solid",
        "Eleiko", "Impulse Fitness", "Pulse Fitness", "Gymleco", "Watson", "Newtech", "Booty Builder",
    ]
}
