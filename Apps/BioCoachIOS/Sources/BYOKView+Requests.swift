import BioCoachCoach
import Foundation

extension BYOKView {
    func run(_ operation: @escaping @MainActor () async -> Void) {
        busy = true
        Task {
            defer { busy = false }
            await operation()
        }
    }

    func save() async {
        do {
            try await store.saveSecret(
                key.trimmingCharacters(in: .whitespacesAndNewlines),
                forKey: platform.rawValue
            )
            key = ""
            status = "Key saved."
        } catch {
            status = "Could not save the key."
        }
    }

    func remove() async {
        do {
            try await store.deleteSecret(forKey: platform.rawValue)
            key = ""
            brief = nil
            proposedStarterUpdate = nil
            starterReviewStatus = nil
            status = "Key removed."
        } catch {
            status = "Could not remove the key."
        }
    }

    func ask() async {
        brief = nil
        proposedStarterUpdate = nil
        starterReviewStatus = nil
        do {
            guard let estimate = Decimal(string: estimatedMaximumCost, locale: .current), estimate >= 0 else {
                status = "Enter a request cost estimate to check the provider budget."
                return
            }
            guard let savedKey = try await store.readSecret(forKey: platform.rawValue) else {
                status = "Save a \(platform.displayName) API key to ask."
                return
            }
            let selected = BYOKCoachProvider(
                platform: platform,
                apiKey: savedKey,
                transport: BYOKURLSessionTransport()
            )
            let (grants, alternatives) = try await configuredFallbacks()
            let outcome = await CoachProviderRouter().generateDailyBrief(
                request: request,
                selected: selected,
                alternatives: alternatives,
                policy: CoachRoutingPolicy(
                    estimatedMaximumCost: estimate,
                    authorizations: grants
                )
            )
            brief = outcome.response
            status = outcome.backendKind == nil
                ? "Provider unavailable or not approved. Your local action is shown."
                : nil
            if outcome.backendKind != nil {
                await checkStarterWeek()
            }
        } catch {
            status = "\(platform.displayName) is unavailable. Your local action is shown."
        }
    }

    func configuredFallbacks() async throws -> (
        grants: [CoachProviderAuthorization],
        providers: [any CoachProviderProtocol]
    ) {
        var grants: [CoachProviderAuthorization] = []
        var providers: [any CoachProviderProtocol] = []
        for candidate in BYOKPlatform.allCases {
            guard let grant = try await authorizationStore.authorization(for: candidate.backendKind) else {
                continue
            }
            grants.append(grant)
            guard
                candidate != platform,
                grant.approvedAsFallback,
                let candidateKey = try await store.readSecret(forKey: candidate.rawValue)
            else {
                continue
            }
            providers.append(BYOKCoachProvider(
                platform: candidate,
                apiKey: candidateKey,
                transport: BYOKURLSessionTransport()
            ))
        }
        return (grants, providers)
    }
}
