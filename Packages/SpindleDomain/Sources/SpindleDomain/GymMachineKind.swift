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

    /// The machine a placard is titled with, from its lines in reading order. Nil when the title is unclear.
    /// The title is the first line that says more than the maker, and it must name a machine in full.
    /// Anything
    /// below it, such as muscles, exercises or instructions, never does.
    public static func titled(in lines: [String]) -> Self? {
        let content = lines.map(titleWords).filter { !$0.isEmpty }
        guard let first = content.first else { return nil }
        let second = content.count > 1 ? content[1] : []
        // A name may run over two lines, and its variant may be printed below it, as in "Leg Curl, Lying".
        let whole = match(first + second, alone: true) ?? match(second + first, alone: true)
        let usesTwo = !second.isEmpty && whole != nil
        guard let title = usesTwo ? whole : match(first, alone: true) else { return nil }
        if !usesTwo, !second.isEmpty, second.allSatisfy(variants.contains) {
            // "Leg Press" above "Seated" is another machine than the plain one.
            return nil
        }
        let rest = content.dropFirst(usesTwo ? 2 : 1)
        if muscles.contains(first), !rest.isEmpty {
            return nil
        }
        // A station lists its exercises below its name. Otherwise a second machine leaves the choice open.
        let others = rest.filter { !muscles.contains($0) }.compactMap { match($0, alone: true) }
        return title.isStation || others.allSatisfy { $0 == title } ? title : nil
    }

    /// The machine in a name the user gave, such as "Old leg press by the door".
    public static func named(_ name: String) -> Self? {
        match(ExerciseNames.words(name), alone: false)
    }

    /// Whether its own name covers many exercises, which placards list one by one.
    private var isStation: Bool {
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
    private static func match(_ words: [String], alone: Bool) -> Self? {
        let fits = all.flatMap { kind in
            kind.labels.filter { !alone || $0.count == words.count }.compactMap { label in
                ExerciseNames.misreadLetters(of: label, in: words)
                    .map { Fit(kind: kind, length: label.count, misread: $0) }
            }
        }
        guard let best = fits.max(by: { $0.rank < $1.rank }) else { return nil }
        return fits.allSatisfy { $0.rank != best.rank || $0.kind == best.kind } ? best.kind : nil
    }

    /// The line without its maker, model numbers and words every machine can carry.
    private static func titleWords(in line: String) -> [String] {
        var words = ExerciseNames.words(line)
        for maker in (makers + ["Iso Lateral"]).map(ExerciseNames.words) {
            if let start = words.indices.first(where: { words[$0...].starts(with: maker) }) {
                words.removeSubrange(start ..< start + maker.count)
            }
        }
        let bare = words.filter { !$0.contains(where: \.isNumber) && !commonWords.contains($0) }
        // "Smith Machine" and "Maszyna Smitha" are names, so the full line is tried first.
        return match(words, alone: true) == nil ? bare : words
    }

    /// Lines that usually list what a machine trains. Alone on a placard they still name it.
    private static let muscles: Set<[String]> = Set([
        "Pectoral", "Pectorals", "Abdominal", "Abdominals", "Lower Back", "Calf", "Calves", "Brzuch", "Прес",
    ].map(ExerciseNames.words))

    /// Words that turn a machine into a variant of it.
    private static let variants = Set([
        "seated seat lying prone kneeling standing horizontal vertical incline inclined decline overhead",
        "rear front side lateral reverse low high upper lower assisted 45 degree single leg arm unilateral",
        "siedzac siedzaca lezac lezaca stojac stojaca klekajac pozioma poziomy pionowa pionowy skos skosna",
        "dodatni ujemny dolny gorny dolna gorna tylny przedni boczny jednonoz jednorecznie",
        "сидячи лежачи стоячи горизонтальнии вертикальнии похилии нахилі нижніи верхніи задніи передніи",
    ].flatMap { $0.split(separator: " ").map(String.init) })

    private static let commonWords: Set = [
        "machine", "maszyna", "maszyny", "тренажер", "selectorized", "plate", "loaded", "iso", "pro", "elite",
        "series", "selection", "signature", "max", "kg", "lb", "lbs", "converging", "diverging", "and", "i",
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
