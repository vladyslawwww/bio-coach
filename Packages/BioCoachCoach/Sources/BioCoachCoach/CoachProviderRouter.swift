/// Tries the selected provider and approved alternatives, then stays local.
public struct CoachProviderRouter: Sendable {
    public init() {}

    public func generateDailyBrief(
        request: CoachingBriefRequest,
        selected: any CoachProviderProtocol,
        alternatives: [any CoachProviderProtocol],
        policy: CoachRoutingPolicy
    ) async -> CoachRoutingOutcome {
        let selectedAuthorization = authorization(for: selected.backendKind, in: policy.authorizations)
        guard
            let selectedAuthorization,
            selectedAuthorization.covers(
                categories: selected.dataCategories,
                estimatedCost: policy.estimatedMaximumCost,
                requiresFallbackApproval: false
            )
        else {
            return localOutcome(for: request)
        }

        do {
            let response = try await selected.generateDailyBrief(request: request)
            return CoachRoutingOutcome(backendKind: selected.backendKind, response: response)
        } catch {
            for alternative in alternatives where alternative.backendKind != selected.backendKind {
                guard
                    let fallbackAuthorization = authorization(
                        for: alternative.backendKind,
                        in: policy.authorizations
                    ),
                    fallbackAuthorization.covers(
                        categories: alternative.dataCategories,
                        estimatedCost: policy.estimatedMaximumCost,
                        requiresFallbackApproval: true
                    ),
                    alternative.dataCategories.isSubset(of: selected.dataCategories)
                else {
                    continue
                }

                do {
                    let response = try await alternative.generateDailyBrief(request: request)
                    return CoachRoutingOutcome(backendKind: alternative.backendKind, response: response)
                } catch {
                    continue
                }
            }
            return localOutcome(for: request)
        }
    }

    func authorization(
        for backendKind: CoachBackendKind,
        in authorizations: [CoachProviderAuthorization]
    ) -> CoachProviderAuthorization? {
        authorizations.first { $0.backendKind == backendKind }
    }

    private func localOutcome(for request: CoachingBriefRequest) -> CoachRoutingOutcome {
        CoachRoutingOutcome(
            backendKind: nil,
            response: OfflineDailyCoach().brief(scores: request.scores, finding: request.findings.first)
        )
    }
}
