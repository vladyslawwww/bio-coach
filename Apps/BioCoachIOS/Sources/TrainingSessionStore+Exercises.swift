import BioCoachCoach
import BioCoachDomain
import Foundation

@MainActor
extension TrainingSessionStore {
    @discardableResult
    func updateVenuePreferences(_ preferences: TrainingVenuePreferences) async -> Bool {
        await coordinator.updateVenuePreferences(preferences)
    }

    func generateExercise(for request: ExerciseGenerationRequest) async -> TrainingExerciseDefinition? {
        let configuration: ExerciseProviderConfiguration
        do {
            configuration = try await exerciseProviderConfiguration()
        } catch {
            state.refreshNotice = "Coach permission or key could not be read. "
                + "Manual entry is still available."
            return nil
        }
        guard let selected = configuration.providers.first else {
            state.refreshNotice = "No approved coach provider is available. "
                + "You can enter an exercise manually."
            return nil
        }
        let outcome = await CoachProviderRouter().generateExercise(
            request: request,
            selected: selected,
            alternatives: Array(configuration.providers.dropFirst()),
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: Decimal(1) / 100,
                authorizations: configuration.authorizations
            )
        )
        guard let proposal = outcome.proposal else {
            #if DEBUG
                if AppLaunchScenario.current() == .releaseProof {
                    state.refreshNotice = "Synthetic Gemini provider failure. Manual entry remains available."
                    return nil
                }
            #endif
            state.refreshNotice = "No suitable suggestion is available. You can enter an exercise manually."
            return nil
        }
        return await persistGeneratedProposal(proposal, for: request)
    }

    private func persistGeneratedProposal(
        _ proposal: ExerciseGenerationProposal,
        for request: ExerciseGenerationRequest
    ) async -> TrainingExerciseDefinition? {
        let exerciseID = "generated-\(UUID().uuidString.lowercased())"
        let verificationID = TrainingExerciseIdentity.id(for: proposal.name)
        let demoURL = await demoVerifier.verifiedDemoURL(
            for: verificationID,
            candidates: proposal.demoCandidates,
            preferredSources: state.venuePreferences.preferredDemoSources ?? []
        )
        let exercise = proposal.definition(id: exerciseID, verifiedDemoURL: demoURL)
        _ = await saveExercise(exercise, selectsForWorkout: false)
        let saved = state.venuePreferences.exerciseLibrary ?? []
        guard
            let resolved = matchingSavedExercise(for: exercise, in: saved),
            resolved.isSuitable(for: request.stimulus, availableEquipment: request.availableEquipment)
        else {
            state.refreshNotice = "An existing exercise uses that name with different equipment. "
                + "Enter a custom exercise manually."
            return nil
        }
        state.refreshNotice = "Suggestion saved. Review its cues and choose a calibration load."
        return resolved
    }

    @discardableResult
    func saveExercise(_ exercise: TrainingExerciseDefinition, selectsForWorkout: Bool) async -> Bool {
        var library = TrainingExerciseLibrary(exercises: state.venuePreferences.exerciseLibrary ?? [])
        library.save(exercise)
        guard
            let persisted = library.exercises.first(where: { $0.id == exercise.id }),
            persisted == exercise
        else {
            state.refreshNotice = "An exercise with that name already exists. Choose a different name."
            return false
        }
        var preferences = state.venuePreferences
        preferences.exerciseLibrary = library.exercises
        guard await coordinator.updateVenuePreferences(preferences) else {
            state.refreshNotice = "This exercise could not be saved. Try again."
            return false
        }
        if selectsForWorkout {
            applyExerciseToDraft(persisted)
        }
        return true
    }

    private func applyExerciseToDraft(_ saved: TrainingExerciseDefinition) {
        state.draft.exerciseName = saved.name
        state.draft.exerciseID = saved.id
        state.draft.machineID = nil
        state.draft.swapOriginMachineID = nil
        state.draft.swapOriginExerciseID = nil
        state.draft.loadKg = saved.loadType == .bodyweight ? 0 : saved.loadIncrementKg
        state.draft.reps = 10
        state.draft.activeTarget = nil
    }

    private func matchingSavedExercise(
        for exercise: TrainingExerciseDefinition,
        in exercises: [TrainingExerciseDefinition]
    ) -> TrainingExerciseDefinition? {
        exercises.first(where: { $0.id == exercise.id })
            ?? exercises.first(where: {
                TrainingExerciseIdentity.id(for: $0.name) == TrainingExerciseIdentity.id(for: exercise.name)
            })
    }

    func savePreferredDemoSources(_ sources: [String]) async {
        var preferences = state.venuePreferences
        preferences.preferredDemoSources = sources
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        await coordinator.updateVenuePreferences(preferences)
    }
}
