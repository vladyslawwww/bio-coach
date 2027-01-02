/// Reads the machine from the text of its placard.
public extension GymMachineKind {
    /// The machine a placard is titled with, from its lines in reading order. Nil when the title is unclear.
    /// The title is the first line that says more than the maker, and it must name a machine in full.
    /// A short line with any word that is not accounted for may make it another machine, as "Decline" does
    /// below "Chest Press", so it leaves the title unclear.
    static func titled(in lines: [String]) -> Self? {
        let content = lines.map(titleWords).filter { !$0.isEmpty }
        guard let title = title(of: content) else { return nil }
        let rest = content.dropFirst(title.lineCount)
        if muscleTitles.contains(content[0]), title.lineCount == 1, !rest.isEmpty {
            return nil
        }
        // A station lists its exercises below its name.
        guard title.kind.isStation || rest.allSatisfy(title.kind.allows) else {
            return nil
        }
        if lines.contains(where: statesAngle), !angledKinds.contains(title.kind.name) {
            return nil
        }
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
        let exerciseWords = Set(exerciseNames.flatMap(ExerciseNames.words))
        return line.count > Self.longestName || line.contains(where: Self.instructions.contains)
            || line
            .allSatisfy {
                exerciseWords.contains($0) || Self.notes.contains($0) || trainedMuscles.contains($0)
            }
    }

    /// Words in a line that may still be a name. Longer lines are sentences.
    private static let longestName = 4

    /// "30° Chest Press" is an incline press, while a leg press is usually angled.
    private static let angledKinds: Set = ["Leg Press", "Hack Squat"]

    private static func statesAngle(_ line: String) -> Bool {
        let words = ExerciseNames.words(line)
        return words.count <= longestName + 1
            &&
            (line.contains("°") || words
                .contains { ["degree", "degrees", "stopni", "градусів"].contains($0) })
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

    /// Names that usually list what a machine trains. Alone on a placard they still name it.
    private static let muscleTitles = Set([
        "Pectoral", "Pectorals", "Abdominal", "Abdominals", "Lower Back", "Calf", "Calves", "Brzuch", "Прес",
    ].map(ExerciseNames.words))

    /// A line with one of these tells how to use the machine.
    private static let instructions = vocabulary(
        "adjust select keep handles handle pad pads height pin exhale inhale breathe grip push slowly return",
        "ustaw wyreguluj uchwyty uchwyt siedzisko oparcie wydech wdech trzymaj usiadz powoli",
        "відрегулюите встановіть ручки сидіння спинку видих вдих тримаите сядьте повільно"
    )

    /// Words that say nothing about which machine it is.
    private static let notes = vocabulary(
        "start finish end position warning caution instructions muscle muscles trained",
        "worked primary secondary",
        "uwaga instrukcja miesnie pozycja koniec увага інструкція мязи початок кінець"
    )

    private static let commonWords: Set = [
        "machine", "maszyna", "maszyny", "тренажер", "selectorized", "plate", "loaded", "iso", "pro", "elite",
        "series", "selection", "signature", "max", "kg", "lb", "lbs", "converging", "diverging", "and", "i",
        "degree", "degrees", "stopni", "градусів",
    ]

    static func vocabulary(_ lines: String...) -> Set<String> {
        Set(lines.flatMap(ExerciseNames.words))
    }
}
