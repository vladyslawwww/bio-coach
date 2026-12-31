public struct GymExerciseSubstitutions: Codable, Equatable, Sendable {
    public let machines: [RankedGymMachineAlternative]
    public let exercises: [TrainingExerciseDefinition]
}

public extension TrainingVenueProfile {
    func substitutions(
        movement: TrainingCoverageGroup,
        exercise: String,
        excludingMachineID: String?,
        library: [TrainingExerciseDefinition]
    ) -> GymExerciseSubstitutions {
        let candidates = (machines ?? []).map { machine in
            var details = machine
            details.photoData = nil
            return details
        }
        let available = Set(equipment.map(TrainingExerciseIdentity.id(for:)))
        let original = TrainingExerciseIdentity.id(for: exercise)
        let exercises = library.filter { candidate in
            candidate.stimulus == movement && TrainingExerciseIdentity.id(for: candidate.name) != original
                && candidate.exerciseCategory != .machine
                && (candidate.exerciseCategory == .bodyweight && candidate.equipment.isEmpty
                    || !candidate.equipment.isEmpty && candidate.equipment.allSatisfy {
                        available.contains(TrainingExerciseIdentity.id(for: $0))
                    })
        }
        return GymExerciseSubstitutions(
            machines: GymMachineAlternativeRanker.rank(
                machines: candidates,
                exerciseName: exercise,
                movementGroup: movement,
                excluding: excludingMachineID
            ),
            exercises: exercises
        )
    }
}
