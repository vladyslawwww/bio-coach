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

    /// Searches by name, then by muscle and equipment. Names include Polish, Ukrainian, gym shorthand and
    /// small
    /// typos. The closest name comes first.
    public static func search(
        query: String,
        muscle: MuscleGroup? = nil,
        equipment: EquipmentKind? = nil
    ) -> [ExerciseDefinition] {
        let allowed = all.filter {
            (muscle == nil || $0.primaryMuscle == muscle) && (equipment == nil || $0.equipment == equipment)
        }
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return allowed.sorted(by: preferredOrder) }
        let words = ExerciseNames.words(typed)
        let named = allowed.compactMap { item in ExerciseNames.fit(words, to: item).map { (item, $0) } }
            .sorted { $0.1 == $1.1 ? preferredOrder($0.0, $1.0) : $0.1 < $1.1 }
            .map(\.0)
        let related = allowed.filter { item in
            !named.contains { $0.id == item.id } && [
                item.name, item.primaryMuscle.displayName, item.equipment.displayName,
            ].contains { $0.lowercased().contains(typed) }
        }
        return named + related.sorted(by: preferredOrder)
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
