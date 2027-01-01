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

    /// The machine a placard is titled with, from its lines in reading order. Nil when the title is unclear.
    /// Only a line that says nothing else is a title, so an instruction or an exercise list names no machine.
    public static func titled(in lines: [String]) -> Self? {
        let words = lines.map { titleWords(in: $0) }
        var titles: [Self] = []
        var index = 0
        while index < words.count {
            // A name is often printed over two lines.
            let nextTwo = index + 1 < words.count ? words[index] + words[index + 1] : []
            let (one, two) = (match(words[index], alone: true), match(nextTwo, alone: true))
            let usesTwo = (two?.length ?? 0) > (one?.length ?? 0)
            if let found = usesTwo ? two : one, !titles.contains(found.kind) {
                titles.append(found.kind)
            }
            index += usesTwo ? 2 : 1
        }
        guard let first = titles.first else { return nil }
        // A station lists its exercises below its name. Two names of equal standing leave the choice open.
        return titles.count == 1 || first.isStation ? first : nil
    }

    /// The machine in a name the user gave, such as "Old leg press by the door".
    public static func named(_ name: String) -> Self? {
        match(ExerciseNames.words(name), alone: false)?.kind
    }

    /// Whether its own name covers many exercises, which placards list one by one.
    private var isStation: Bool {
        exerciseNames.count > 2
    }

    private static func match(_ words: [String], alone: Bool) -> (kind: Self, length: Int)? {
        var best: (kind: Self, length: Int)?
        var bestMisread = 0
        for kind in all {
            for label in kind.labels where !alone || label.count == words.count {
                guard let misread = ExerciseNames.misreadLetters(of: label, in: words) else { continue }
                if best.map({ ($0.length, -bestMisread) < (label.count, -misread) }) ?? true {
                    best = (kind, label.count)
                    bestMisread = misread
                }
            }
        }
        return best
    }

    /// The line without its maker, model numbers and words every machine can carry.
    private static func titleWords(in line: String) -> [String] {
        var words = ExerciseNames.words(line)
        for maker in makers.map(ExerciseNames.words) {
            if let start = words.indices.first(where: { words[$0...].starts(with: maker) }) {
                words.removeSubrange(start ..< start + maker.count)
            }
        }
        let bare = words.filter { !$0.contains(where: \.isNumber) && !commonWords.contains($0) }
        // "Smith Machine" and "Maszyna Smitha" are names, so the full line is tried first.
        return match(words, alone: true) == nil ? bare : words
    }

    private static let commonWords: Set = [
        "machine", "maszyna", "maszyny", "тренажер", "selectorized", "plate", "loaded", "iso", "pro", "elite",
        "series", "max", "kg", "lb", "lbs", "converging", "diverging", "and", "i",
    ]

    /// A machine maker printed on the placard.
    public static func maker(in lines: [String]) -> String? {
        let words = lines.map(ExerciseNames.words)
        return makers.first { maker in
            let label = ExerciseNames.words(maker)
            return words.contains { ExerciseNames.misreadLetters(of: label, in: $0) != nil }
        }
    }

    private static let makers = [
        "Technogym", "Life Fitness", "Hammer Strength", "Matrix", "Precor", "Cybex", "Nautilus", "Gym80",
        "Panatta", "Atlantis", "Arsenal Strength", "Prime Fitness", "Star Trac", "Hoist", "Body-Solid",
        "Eleiko", "Impulse Fitness", "Pulse Fitness", "Gymleco", "Watson", "Newtech", "Booty Builder",
    ]
}
