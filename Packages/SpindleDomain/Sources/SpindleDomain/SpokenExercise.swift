/// An exercise someone can name: from the catalog, a gym machine or their own history.
public struct NamedExercise: Hashable, Sendable {
    public let name: String
    public let id: String?

    public init(name: String, id: String?) {
        self.name = name
        self.id = id
    }
}

public extension ExerciseCatalog {
    /// The exercise meant by a spoken name, or nil when the words fit none or several in full.
    /// The user's own names come first. "Deadlift" alone is never taken for a Romanian deadlift.
    static func exercise(spoken text: String, own: [NamedExercise]) -> NamedExercise? {
        let words = ExerciseNames.words(text)
        guard !words.isEmpty else { return nil }
        let exact = own.filter { ExerciseNames.words($0.name) == words }
        if let first = exact.first {
            return Set(exact.map(\.id)).count == 1 ? first : nil
        }
        let spoken = words.map { ExerciseNames.Typed(spoken: $0) }
        for loosely in [false, true] {
            let mine = own.filter {
                ExerciseNames.fit(spoken, to: ExerciseNames.words($0.name), loosely: loosely)?
                    .unmatchedNameWords == 0
            }
            let known = all.filter {
                ExerciseNames.fullyNames($0, spoken, loosely: loosely)
            }.map { NamedExercise(name: $0.name, id: $0.id) }
            let found = Set(mine + known)
            if !found.isEmpty {
                return found.count == 1 ? found.first : nil
            }
        }
        return nil
    }
}
