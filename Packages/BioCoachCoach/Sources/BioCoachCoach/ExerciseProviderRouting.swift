import Foundation

public extension CoachProviderRouter {
    /// Routes exercise creation through provider grants, fallback approval, and the request budget.
    /// Unsuitable or failed results preserve the offline manual-entry path.
    func generateExercise(
        request: ExerciseGenerationRequest,
        selected: any ExerciseGenerationProviderProtocol,
        alternatives: [any ExerciseGenerationProviderProtocol],
        policy: CoachRoutingPolicy
    ) async -> ExerciseGenerationOutcome {
        guard isAuthorized(selected, request: request, policy: policy, requiresFallback: false) else {
            return ExerciseGenerationOutcome(backendKind: nil, proposal: nil)
        }
        if
            let proposal = await proposal(from: selected, request: request),
            proposal.isSuitable(for: request)
        {
            return ExerciseGenerationOutcome(backendKind: selected.backendKind, proposal: proposal)
        }
        return await fallbackExercise(
            request: request,
            selected: selected,
            alternatives: alternatives,
            policy: policy
        )
    }

    private func fallbackExercise(
        request: ExerciseGenerationRequest,
        selected: any ExerciseGenerationProviderProtocol,
        alternatives: [any ExerciseGenerationProviderProtocol],
        policy: CoachRoutingPolicy
    ) async -> ExerciseGenerationOutcome {
        for alternative in alternatives {
            guard
                alternative.backendKind != selected.backendKind,
                alternative.exerciseDataCategories.isSubset(of: selected.exerciseDataCategories),
                isAuthorized(
                    alternative,
                    request: request,
                    policy: policy,
                    requiresFallback: true
                ),
                let proposal = await proposal(from: alternative, request: request),
                proposal.isSuitable(for: request)
            else { continue }
            return ExerciseGenerationOutcome(backendKind: alternative.backendKind, proposal: proposal)
        }
        return ExerciseGenerationOutcome(backendKind: nil, proposal: nil)
    }

    private func isAuthorized(
        _ provider: any ExerciseGenerationProviderProtocol,
        request: ExerciseGenerationRequest,
        policy: CoachRoutingPolicy,
        requiresFallback: Bool
    ) -> Bool {
        guard let grant = authorization(for: provider.backendKind, in: policy.authorizations)
        else { return false }
        return grant.covers(
            categories: provider.exerciseDataCategories,
            estimatedCost: policy.estimatedMaximumCost,
            requiresFallbackApproval: requiresFallback
        )
    }

    private func proposal(
        from provider: any ExerciseGenerationProviderProtocol,
        request: ExerciseGenerationRequest
    ) async -> ExerciseGenerationProposal? {
        do {
            return try await provider.generateExercise(request: request)
        } catch {
            return nil
        }
    }
}
