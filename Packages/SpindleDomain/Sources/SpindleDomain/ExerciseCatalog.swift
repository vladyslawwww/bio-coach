import Foundation

/// Curated science-based hypertrophy exercise library with SFR and smart substitution ranking.
public enum ExerciseCatalog {
    /// Complete built-in library across all 14 hypertrophy muscle groups.
    public static let all: [ExerciseDefinition] = upperPushExercises
        + upperPullAndArmExercises
        + lowerAndCoreExercises
        + specialtyExercises

    /// Exact ID lookup.
    public static func find(id: String) -> ExerciseDefinition? {
        all.first { $0.id == id }
    }

    /// Short names people type or say.
    private static let aliases: [String: String] = [
        "bench press": "flat_bb_bench",
        "squat": "back_squat",
        "deadlift": "romanian_deadlift",
        "overhead press": "seated_db_ohp",
        "barbell row": "barbell_bent_row",
        "pull-up": "pull_up",
        "pullup": "pull_up",
    ]

    /// Case-insensitive exact, alias, or partial name lookup.
    public static func match(name: String) -> ExerciseDefinition? {
        let query = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return nil
        }
        if let exact = all.first(where: { $0.name.lowercased() == query }) {
            return exact
        }
        if let aliasID = aliases[query], let aliased = find(id: aliasID) {
            return aliased
        }
        return all.first {
            $0.name.lowercased().contains(query) || query.contains($0.name.lowercased())
        }
    }

    /// Searches by name, muscle and equipment. Names include Polish, Ukrainian, gym shorthand and small
    /// typos.
    /// The closest name comes first. Pass every filter here: a typo is looked for only among `isAllowed`.
    public static func search(
        query: String,
        muscle: MuscleGroup? = nil,
        where isAllowed: (ExerciseDefinition) -> Bool = { _ in true }
    ) -> [ExerciseDefinition] {
        let allowed = all.filter { (muscle == nil || $0.primaryMuscle == muscle) && isAllowed($0) }
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return allowed.sorted(by: preferredOrder) }
        let labelled = allowed.filter { item in
            [item.name, item.primaryMuscle.displayName, item.equipment.displayName]
                .contains { $0.lowercased().contains(typed) }
        }.sorted(by: preferredOrder)
        let isMuscleOrEquipment = all.contains {
            [$0.primaryMuscle.displayName, $0.equipment.displayName].contains { $0.lowercased() == typed }
        }
        guard !isMuscleOrEquipment else { return labelled }
        let named = named(ExerciseNames.words(typed), in: allowed)
        return named + labelled.filter { item in !named.contains { $0.id == item.id } }
    }

    /// Whether the text is in full a name of a catalog exercise, in any language or shorthand the search
    /// knows.
    public static func knowsName(_ text: String) -> Bool {
        let words = ExerciseNames.words(text)
        return !words.isEmpty && all.contains { ExerciseNames.isName(words, of: $0) }
    }

    /// Typos are considered only when no name contains what was typed, and words from several names of one
    /// exercise only when no single name fits.
    private static func named(_ words: [String], in items: [ExerciseDefinition]) -> [ExerciseDefinition] {
        let typed = words.map { ExerciseNames.Typed($0) }
        for loosely in [false, true] {
            let found = ranked(items) { ExerciseNames.fit(typed, to: $0, loosely: loosely) }
            if !found.isEmpty {
                return found
            }
        }
        return ranked(items) { ExerciseNames.fitAcrossNames(typed, to: $0) }
    }

    private static func ranked(
        _ items: [ExerciseDefinition],
        by fit: (ExerciseDefinition) -> ExerciseNames.Fit?
    ) -> [ExerciseDefinition] {
        items.compactMap { item in fit(item).map { (item: item, fit: $0) } }
            .sorted { $0.fit == $1.fit ? preferredOrder($0.item, $1.item) : $0.fit < $1.fit }
            .map(\.item)
    }

    /// Recommends safer, high-SFR same-muscle replacements when joint pain or equipment limits occur.
    public static func substitutions(
        for exerciseName: String,
        maxJointStress: JointStressTier? = nil,
        preferredEquipment: EquipmentKind? = nil
    ) -> [ExerciseDefinition] {
        guard let current = match(name: exerciseName) else {
            return []
        }
        return all.filter { candidate in
            candidate.id != current.id
                && candidate.primaryMuscle == current.primaryMuscle
                && (maxJointStress == nil || candidate.jointStress <= (maxJointStress ?? .high))
        }
        .sorted { lhs, rhs in
            let lhsRank = (
                preferredEquipment == lhs.equipment ? 0 : 1,
                lhs.jointStress.rawValue,
                -lhs.stimulusToFatigueRatio,
                lhs.name
            )
            let rhsRank = (
                preferredEquipment == rhs.equipment ? 0 : 1,
                rhs.jointStress.rawValue,
                -rhs.stimulusToFatigueRatio,
                rhs.name
            )
            return lhsRank < rhsRank
        }
    }

    static func preferredOrder(_ lhs: ExerciseDefinition, _ rhs: ExerciseDefinition) -> Bool {
        (-lhs.stimulusToFatigueRatio, lhs.jointStress.rawValue, lhs.name)
            < (-rhs.stimulusToFatigueRatio, rhs.jointStress.rawValue, rhs.name)
    }
}
