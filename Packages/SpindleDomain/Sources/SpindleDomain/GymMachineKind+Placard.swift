/// Reads the machine from the text of its placard.
public extension GymMachineKind {
    /// The machine a placard is titled with, from its lines in reading order. Nil when the title is unclear.
    /// The title is the first line that says more than the maker, and it must name a machine in full.
    /// A line that is not accounted for may make it another machine, as "Decline" does below "Chest Press",
    /// so
    /// it leaves the title unclear.
    static func titled(in lines: [String]) -> Self? {
        let content = lines.map(titleWords).filter { !$0.isEmpty }
        guard
            let title = title(of: content),
            !lines.contains(where: title.kind.isContradicted) else { return nil }
        let rest = content.dropFirst(title.lineCount)
        if muscleTitles.contains(content[0]), title.lineCount == 1, !rest.allSatisfy(isInstruction) {
            return nil
        }
        // A station lists its exercises below its name.
        guard title.kind.isStation || rest.allSatisfy(title.kind.allows) else { return nil }
        let isIsoLateral = lines.contains {
            ExerciseNames.misreadLetters(of: ["iso", "lateral"], in: ExerciseNames.words($0)) != nil
        }
        let sideBySide = all.first { $0.name == "Iso-Lateral " + title.kind.name }
        return isIsoLateral ? sideBySide ?? title.kind : title.kind
    }
}

extension GymMachineKind {
    private struct Title {
        let kind: GymMachineKind
        let lineCount: Int
    }

    /// A name may run over two lines, and its variant may be printed below it, as in "Leg Curl, Lying".
    private static func title(of content: [[String]]) -> Title? {
        guard let first = content.first else { return nil }
        if content.count > 1, let kind = match(first + content[1], alone: true) ?? match(
            content[1] + first,
            alone: true
        ) {
            return Title(kind: kind, lineCount: 2)
        }
        return match(first, alone: true).map { Title(kind: $0, lineCount: 1) }
    }

    /// Whether a line below the title leaves it the same machine: its name again or in another language, the
    /// muscles it trains, its exercises, or how to use it.
    private func allows(_ line: [String]) -> Bool {
        if line.allSatisfy(trainedMuscles.contains) {
            return true
        }
        if let other = Self.match(line, alone: true) {
            return other == self
        }
        let known = Set(exerciseNames.flatMap(ExerciseNames.words)).union(Self.notes).union(trainedMuscles)
        return Self.isInstruction(line) || line.allSatisfy(known.contains)
    }

    /// Whether a line tells how to use the machine: "Adjust seat height", "Press the handles forward".
    private static func isInstruction(_ line: [String]) -> Bool {
        guard let first = line.first, line.count > 1 else { return false }
        return line.contains(where: orders.contains)
            || line.count > 2 && motions.contains(first) && line.contains(where: handled.contains)
    }

    private static let angledKinds: Set = ["Leg Press", "Hack Squat", "Back Extension"]

    /// What a line says about the machine beside its name: an angle, more than one station or the kind of
    /// weight.
    private func isContradicted(by line: String) -> Bool {
        let line = line.lowercased()
        let angles = line.matches(of: /(\d+) ?(?:°|º|deg|st\.|stop|гр|град)/)
        // "30° Chest Press" is an incline press, while a leg press usually has 45°. A sentence may mention
        // one.
        let isHeading = ExerciseNames.words(line).count <= 5
        if isHeading, angles.contains(where: { $0.1 != "45" || !Self.angledKinds.contains(name) }) {
            return true
        }
        if line.contains(/\d ?-? ?(?:w|in|в|у) ?-? ?1(?!\d)/), !name.contains(" and "), !isStation {
            return true
        }
        // Its exercises are done on a cable, and those of a leg press with a stack are not at 45°.
        return name == "Low Row" && line.contains("plate") || name == "Leg Press" && line
            .contains("selectori")
    }

    /// The line without its maker, model numbers and words every machine can carry.
    private static func titleWords(in line: String) -> [String] {
        var words = ExerciseNames.words(line)
        for maker in makers {
            remove(maker, from: &words)
        }
        // "Smith Machine" is a name, so the full line is tried first.
        guard match(words, alone: true) == nil else { return words }
        remove("Iso Lateral", from: &words)
        let bare = words.filter { !$0.contains(where: \.isNumber) && !commonWords.contains($0) }
        // "PL-204" is a model, not a line of the name.
        let isModel = words.contains { $0.contains(where: \.isNumber) }
            && bare.allSatisfy { $0.count <= 3 } && match(bare, alone: true) == nil
        return isModel ? [] : bare
    }

    private static func remove(_ phrase: String, from words: inout [String]) {
        let phrase = ExerciseNames.words(phrase)
        if let start = words.indices.first(where: { words[$0...].starts(with: phrase) }) {
            words.removeSubrange(start ..< start + phrase.count)
        }
    }

    /// Names that usually list what a machine trains. Alone on a placard they still name it.
    private static let muscleTitles = Set([
        "Pectoral", "Pectorals", "Abdominal", "Abdominals", "Lower Back", "Calf", "Calves", "Brzuch", "Прес",
    ].map(ExerciseNames.words))

    private static let orders = vocabulary(
        "adjust keep hold place sit set exhale inhale breathe avoid do use always",
        "ustaw wyreguluj dostosuj trzymaj usiadz wykonuj unikaj nie",
        "відрегулюите встановіть тримаите сядьте виконуите уникаите не"
    )
    /// Words that name exercises too, so the line has to say what is moved.
    private static let motions = vocabulary("press push pull lower raise extend return")
    private static let handled = vocabulary("handles handle weight pads pad bar arms legs elbows knees")

    /// Words that say nothing about which machine it is.
    private static let notes = vocabulary(
        "start finish end position warning caution instructions muscle muscles trained",
        "worked primary secondary",
        "uwaga instrukcja miesnie pozycja koniec увага інструкція м язи початок кінець"
    )

    private static let commonWords: Set = [
        "machine", "maszyna", "maszyny", "тренажер", "selectorized", "plate", "loaded", "iso", "pro", "elite",
        "series", "selection", "signature", "max", "kg", "lb", "lbs", "converging", "diverging", "and", "i",
        "in",
        "degree", "degrees", "stopni", "градусів",
    ]

    static func vocabulary(_ lines: String...) -> Set<String> {
        Set(lines.flatMap(ExerciseNames.words))
    }
}
