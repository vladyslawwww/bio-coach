import BioCoachCoach
import BioCoachDomain
import Foundation

@MainActor
extension TrainingSessionStore {
    func updateVenuePreferences(_ preferences: TrainingVenuePreferences) async {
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
        let exerciseID = "generated-\(UUID().uuidString.lowercased())"
        let verificationID = TrainingExerciseIdentity.id(for: proposal.name)
        let demoURL = await demoVerifier.verifiedDemoURL(
            for: verificationID,
            candidates: proposal.demoCandidates,
            preferredSources: state.venuePreferences.preferredDemoSources ?? []
        )
        let exercise = proposal.definition(id: exerciseID, verifiedDemoURL: demoURL)
        await saveExercise(exercise, selectsForWorkout: false)
        state.refreshNotice = "Suggestion saved. Review its cues and choose a calibration load."
        return state.venuePreferences.exerciseLibrary?.first(where: { $0.id == exercise.id })
            ?? exercise
    }

    func saveExercise(_ exercise: TrainingExerciseDefinition, selectsForWorkout: Bool) async {
        var library = TrainingExerciseLibrary(exercises: state.venuePreferences.exerciseLibrary ?? [])
        library.save(exercise)
        var preferences = state.venuePreferences
        preferences.exerciseLibrary = library.exercises
        if selectsForWorkout {
            let saved = library.exercises.first(where: { $0.id == exercise.id })
                ?? library.exercises.first(where: {
                    TrainingExerciseIdentity.id(for: $0.name)
                        == TrainingExerciseIdentity.id(for: exercise.name)
                })
            if let saved {
                state.draft.exerciseName = saved.name
                state.draft.exerciseID = saved.id
                state.draft.machineID = nil
                state.draft.swapOriginMachineID = nil
                state.draft.swapOriginExerciseID = nil
                state.draft.loadKg = saved.loadType == .bodyweight ? 0 : saved.loadIncrementKg
                state.draft.reps = 10
                state.draft.activeTarget = nil
            }
        }
        await coordinator.updateVenuePreferences(preferences)
    }

    func savePreferredDemoSources(_ sources: [String]) async {
        var preferences = state.venuePreferences
        preferences.preferredDemoSources = sources
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        await coordinator.updateVenuePreferences(preferences)
    }

    private func exerciseProviderConfiguration() async throws -> ExerciseProviderConfiguration {
        #if DEBUG
            if AppLaunchScenario.current() == .releaseProof {
                let provider = ReleaseProofUnavailableExerciseProvider()
                let authorization = CoachProviderAuthorization(
                    backendKind: provider.backendKind,
                    allowedCategories: provider.exerciseDataCategories,
                    maximumRequestCost: Decimal(1) / 100,
                    approvedAsFallback: false
                )
                return ExerciseProviderConfiguration(providers: [provider], authorizations: [authorization])
            }
        #endif
        let secrets = KeychainSecretStore.shared
        let authorizationStore = KeychainCoachAuthorizationStore(secrets: secrets)
        var authorizations: [CoachProviderAuthorization] = []
        var providers: [any ExerciseGenerationProviderProtocol] = []
        for platform in BYOKPlatform.allCases {
            guard
                let grant = try await authorizationStore.authorization(for: platform.coachBackendKind),
                grant.allowedCategories.contains(.trainingContext), !grant.isRevoked else { continue }
            authorizations.append(grant)
            guard let key = try await secrets.readSecret(forKey: platform.rawValue) else { continue }
            providers.append(BYOKCoachProvider(
                platform: platform,
                apiKey: key,
                transport: BYOKURLSessionTransport()
            ))
        }
        return ExerciseProviderConfiguration(providers: providers, authorizations: authorizations)
    }
}

private struct ExerciseProviderConfiguration {
    let providers: [any ExerciseGenerationProviderProtocol]
    let authorizations: [CoachProviderAuthorization]
}

#if DEBUG
    private struct ReleaseProofUnavailableExerciseProvider: ExerciseGenerationProviderProtocol {
        var backendKind: CoachBackendKind {
            .byokGemini
        }

        var exerciseDataCategories: Set<CoachDataCategory> {
            [.trainingContext]
        }

        func generateExercise(request: ExerciseGenerationRequest) async throws -> ExerciseGenerationProposal {
            throw ReleaseProofProviderFailure.quotaUnavailable
        }
    }

    private enum ReleaseProofProviderFailure: Error {
        case quotaUnavailable
    }
#endif

private extension BYOKPlatform {
    var coachBackendKind: CoachBackendKind {
        switch self {
        case .openAI: .byokOpenAI
        case .anthropic: .byokAnthropic
        case .gemini: .byokGemini
        }
    }
}
