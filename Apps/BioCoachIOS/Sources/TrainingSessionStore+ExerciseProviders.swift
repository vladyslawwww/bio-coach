import BioCoachCoach
import Foundation

extension TrainingSessionStore {
    func exerciseProviderConfiguration() async throws -> ExerciseProviderConfiguration {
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

struct ExerciseProviderConfiguration {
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
