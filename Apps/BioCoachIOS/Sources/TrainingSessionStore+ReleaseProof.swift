import BioCoachDomain

extension TrainingSessionStore {
    func seedReleaseProofVenue() async {
        #if DEBUG
            guard
                AppLaunchScenario.current()?.isReleaseProof == true,
                state.venuePreferences.venues.isEmpty
            else {
                return
            }
            let exercise = TrainingExerciseDefinition(
                id: "release-proof-goblet-squat",
                name: "Goblet Squat",
                primaryMuscle: "Quadriceps",
                secondaryMuscles: ["Glutes"],
                equipment: ["Dumbbell"],
                cues: ["Keep the weight close to your chest.", "Use a comfortable range."],
                stimulus: .lowerBody,
                loadType: .externalLoad,
                loadEntry: .total,
                loadIncrementKg: 2.5
            )
            let machine = GymMachineProfile(
                id: "release-proof-first-machine",
                name: "Uncalibrated Dumbbell Station",
                exerciseName: exercise.name,
                exerciseID: exercise.id,
                movementGroup: .lowerBody
            )
            await coordinator.updateVenuePreferences(TrainingVenuePreferences(
                venues: [TrainingVenueProfile(
                    id: "release-proof-gym",
                    name: "Synthetic gym",
                    equipment: ["Dumbbell"],
                    machines: [machine]
                )],
                defaultVenueID: "release-proof-gym",
                exerciseLibrary: [exercise]
            ))
        #endif
    }
}
