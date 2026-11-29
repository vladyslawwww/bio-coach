public import Foundation

/// User-controlled data categories that can be approved separately for each provider.
public enum CoachDataCategory: String, Codable, Hashable, Sendable {
    case scoreBands
    case correlations
    case goalNotes
    case gymROI
    case progressPhotos
}

/// A revocable, provider-specific grant and per-request spending ceiling.
public struct CoachProviderAuthorization: Codable, Equatable, Sendable {
    public let backendKind: CoachBackendKind
    public let allowedCategories: Set<CoachDataCategory>
    public let maximumRequestCost: Decimal
    public let approvedAsFallback: Bool
    public let isRevoked: Bool

    public init(
        backendKind: CoachBackendKind,
        allowedCategories: Set<CoachDataCategory>,
        maximumRequestCost: Decimal,
        approvedAsFallback: Bool,
        isRevoked: Bool = false
    ) {
        self.backendKind = backendKind
        self.allowedCategories = allowedCategories
        self.maximumRequestCost = maximumRequestCost
        self.approvedAsFallback = approvedAsFallback
        self.isRevoked = isRevoked
    }

    public func revoked() -> Self {
        Self(
            backendKind: backendKind,
            allowedCategories: allowedCategories,
            maximumRequestCost: maximumRequestCost,
            approvedAsFallback: approvedAsFallback,
            isRevoked: true
        )
    }

    func covers(
        categories: Set<CoachDataCategory>,
        estimatedCost: Decimal,
        requiresFallbackApproval: Bool
    ) -> Bool {
        !isRevoked
            && (!requiresFallbackApproval || approvedAsFallback)
            && estimatedCost >= 0
            && maximumRequestCost >= estimatedCost
            && categories.isSubset(of: allowedCategories)
            && !categories.contains(.progressPhotos)
    }
}

/// Result of a provider attempt, including the existing deterministic local fallback.
public struct CoachRoutingOutcome: Equatable, Sendable {
    public let backendKind: CoachBackendKind?
    public let response: CoachingBriefResponse

    public init(backendKind: CoachBackendKind?, response: CoachingBriefResponse) {
        self.backendKind = backendKind
        self.response = response
    }
}

/// Data disclosure and spend estimate shared by the selected provider and every fallback.
public struct CoachRoutingPolicy: Sendable {
    public let estimatedMaximumCost: Decimal
    public let authorizations: [CoachProviderAuthorization]

    public init(
        estimatedMaximumCost: Decimal,
        authorizations: [CoachProviderAuthorization]
    ) {
        self.estimatedMaximumCost = estimatedMaximumCost
        self.authorizations = authorizations
    }
}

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

    private func authorization(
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

/// Stores each provider grant separately through the existing Keychain secret seam.
public actor KeychainCoachAuthorizationStore {
    private let secrets: any SecretStoreProtocol

    public init(secrets: any SecretStoreProtocol) {
        self.secrets = secrets
    }

    public func authorization(for backendKind: CoachBackendKind) async throws -> CoachProviderAuthorization? {
        guard let encoded = try await secrets.readSecret(forKey: key(for: backendKind)) else { return nil }
        return try JSONDecoder().decode(CoachProviderAuthorization.self, from: Data(encoded.utf8))
    }

    public func save(_ authorization: CoachProviderAuthorization) async throws {
        let data = try JSONEncoder().encode(authorization)
        guard let encoded = String(data: data, encoding: .utf8) else {
            throw BYOKCoachError.invalidResponse
        }
        try await secrets.saveSecret(encoded, forKey: key(for: authorization.backendKind))
    }

    public func revoke(for backendKind: CoachBackendKind) async throws {
        try await secrets.deleteSecret(forKey: key(for: backendKind))
    }

    private func key(for backendKind: CoachBackendKind) -> String {
        "coach.authorization.\(backendKind.rawValue)"
    }
}
