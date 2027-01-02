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
        var lines = lines
        // "Iso-Lateral" above "Low Row" belongs to that name.
        if let index = lines.dropLast().firstIndex(where: { ExerciseNames.words($0) == ["iso", "lateral"] }) {
            let prefix = lines.remove(at: index)
            lines[index] = prefix + " " + lines[index]
        }
        let content = lines.map(titleWords).filter { !$0.isEmpty }
        guard let first = content.first else { return nil }
        let second = content.count > 1 ? content[1] : []
        // A name may run over two lines, and its variant may be printed below it, as in "Leg Curl, Lying".
        let forward = !second.isEmpty ? match(first + second, alone: true) : nil
        let whole = forward ?? (!second.isEmpty ? match(second + first, alone: true) : nil)
        let usesTwo = whole != nil
        guard let title = usesTwo ? whole : match(first, alone: true) else { return nil }
        let matched = usesTwo ? (forward != nil ? first + second : second + first) : first
        let rest = content.dropFirst(usesTwo ? 2 : 1)
        if let next = rest.first, !title.isStation, match(next, alone: true) != title, continuesName(next) {
            return nil
        }
        if muscles.contains(matched), !rest.isEmpty {
            return nil
        }
        // A station lists its exercises below its name. Otherwise a second machine leaves the choice open.
        let others = rest.filter { !muscles.contains($0) }.compactMap { match($0, alone: true) }
        return title.isStation || others.allSatisfy { $0 == title } ? title : nil
    }

    /// Whether a line below the name makes it another machine: "Seated" under "Leg Press", "Row" under "Rear
    /// Delt" or "na barki" under "Wyciskanie".
    private static func continuesName(_ line: [String]) -> Bool {
        guard !line.isEmpty, !muscles.contains(line) else { return false }
        // "Odwrotne" below "Rozpiętki" trains the opposite muscle.
        if line.count <= 3, line.contains(where: reversals.contains) {
            return true
        }
        return line.allSatisfy(variants.contains) || line.count <= 2 && line
            .contains(where: movements.contains)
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
        for maker in makers {
            remove(maker, from: &words)
        }
        // "Smith Machine" and "Iso-Lateral Low Row" are names, so the full line is tried first.
        guard match(words, alone: true) == nil else { return words }
        remove("Iso Lateral", from: &words)
        let bare = words.filter { !$0.contains(where: \.isNumber) && !commonWords.contains($0) }
        // "PL-204" is a model, not a line of the name.
        let isModel = bare.count < words.count && words.contains { $0.contains(where: \.isNumber) }
            && bare.allSatisfy { $0.count <= 3 } && match(bare, alone: true) == nil
        return isModel ? [] : bare
    }

    private static func remove(_ phrase: String, from words: inout [String]) {
        let phrase = ExerciseNames.words(phrase)
        if let start = words.indices.first(where: { words[$0...].starts(with: phrase) }) {
            words.removeSubrange(start ..< start + phrase.count)
        }
    }

    /// Lines that usually list what a machine trains. Alone on a placard they still name it.
    private static let muscles: Set<[String]> = Set([
        "Pectoral", "Pectorals", "Abdominal", "Abdominals", "Lower Back", "Calf", "Calves", "Brzuch", "Прес",
    ].map(ExerciseNames.words))

    private static let reversals = Set([
        "reverse rear odwrotny odwrotna odwrotne odwrotnie tyl tylny tylna tylne",
        "зворотнии зворотна зворотне задніи задня задне",
    ].flatMap { $0.split(separator: " ").map(String.init) })

    /// Words that turn a machine into a variant of it.
    private static let variants = Set([
        "seated seat lying prone kneeling standing horizontal vertical incline inclined decline overhead",
        "rear front side lateral reverse low high upper lower assisted single leg arm unilateral",
        "siedzac siedzaca lezac lezaca stojac stojaca klekajac pozioma poziomy poziome pionowa pionowy",
        "pionowe skos skosna skosne dodatni ujemny dolny gorny dolna gorna dolne gorne tylny przedni",
        "boczny tylne przednie boczne jednonoz jednorecznie",
        "сидячи лежачи стоячи горизонтальнии горизонтальна горизонтальне вертикальнии вертикальна",
        "вертикальне похилии похила похиле нахилі нижніи верхніи задніи передніи під кутом",
    ].flatMap { $0.split(separator: " ").map(String.init) })

    /// What a machine does, in the words a name can end with.
    private static let movements = Set([
        "press row fly curl raise extension pulldown pull squat crunch kickback thrust bridge dip chin shrug",
        "twist rotation abduction adduction wyciskanie wioslowanie sciaganie uginanie prostowanie unoszenie",
        "przysiad жим тяга згинання розгинання присідання розведення зведення підиом",
    ].flatMap { $0.split(separator: " ").map(String.init) })

    private static let commonWords: Set = [
        "machine", "maszyna", "maszyny", "тренажер", "selectorized", "plate", "loaded", "iso", "pro", "elite",
        "series", "selection", "signature", "max", "kg", "lb", "lbs", "converging", "diverging", "and", "i",
        "degree", "degrees", "stopni", "градусів",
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
