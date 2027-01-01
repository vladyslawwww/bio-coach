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

    /// Filters exercises by primary muscle and optional equipment.
    public static func exercises(
        for muscle: MuscleGroup,
        equipment: EquipmentKind? = nil
    ) -> [ExerciseDefinition] {
        all.filter { item in
            item.primaryMuscle == muscle && (equipment == nil || item.equipment == equipment)
        }
        .sorted(by: preferredOrder)
    }

    /// Searches the catalog by text query across name, primary muscle, and equipment.
    public static func search(
        query: String,
        muscle: MuscleGroup? = nil,
        equipment: EquipmentKind? = nil
    ) -> [ExerciseDefinition] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return all.filter { item in
            let matchesMuscle = muscle == nil || item.primaryMuscle == muscle
            let matchesEquip = equipment == nil || item.equipment == equipment
            guard matchesMuscle, matchesEquip else {
                return false
            }
            guard !normalized.isEmpty else {
                return true
            }
            return item.name.lowercased().contains(normalized)
                || item.primaryMuscle.displayName.lowercased().contains(normalized)
                || item.equipment.displayName.lowercased().contains(normalized)
        }
        .sorted(by: preferredOrder)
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
