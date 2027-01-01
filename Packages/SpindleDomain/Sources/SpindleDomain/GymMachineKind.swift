/// A common type of gym machine and the exercises people do on it.
public struct GymMachineKind: Equatable, Sendable {
    public let name: String
    /// Main exercise first.
    public let exerciseNames: [String]
    public let movement: TrainingCoverageGroup
    let labels: [[String]]

    init(
        _ name: String,
        _ movement: TrainingCoverageGroup,
        exercises: [String],
        alsoCalled: [String] = []
    ) {
        self.name = name
        self.movement = movement
        exerciseNames = exercises
        labels = ([name] + alsoCalled).map(ExerciseNames.words)
    }

    /// The machine named on a placard or typed by the user. Nil when no line names one. The longest name
    /// wins, so
    /// "Seated Leg Curl" is not taken for a leg curl of another kind.
    public static func named(in lines: [String]) -> Self? {
        let words = lines.map(ExerciseNames.words)
        // A name is often printed over two lines.
        let passages = words + zip(words, words.dropFirst()).map { $0 + $1 }
        var best: (kind: Self, length: Int)?
        for kind in all {
            let length = kind.labels.filter { label in
                passages.contains { ExerciseNames.names(label, in: $0) }
            }.map(\.count).max() ?? 0
            if length > (best?.length ?? 0) {
                best = (kind, length)
            }
        }
        return best?.kind
    }

    /// A machine maker printed on the placard.
    public static func maker(in lines: [String]) -> String? {
        let words = lines.map(ExerciseNames.words)
        return makers.first { maker in
            let label = ExerciseNames.words(maker)
            return words.contains { ExerciseNames.names(label, in: $0) }
        }
    }

    private static let makers = [
        "Technogym", "Life Fitness", "Hammer Strength", "Matrix", "Precor", "Cybex", "Nautilus", "Gym80",
        "Panatta", "Atlantis", "Arsenal Strength", "Prime Fitness", "Star Trac", "Hoist", "Body-Solid",
        "Eleiko", "Impulse Fitness", "Pulse Fitness", "Gymleco", "Watson", "Newtech", "Booty Builder",
    ]
}
