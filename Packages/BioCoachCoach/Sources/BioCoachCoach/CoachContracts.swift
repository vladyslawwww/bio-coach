import BioCoachAnalytics
public import BioCoachDomain
public import Foundation

/// Supported API-key coaching backends.
public enum CoachBackendKind: String, Codable, Sendable {
    case byokAnthropic
    case byokOpenAI
    case byokGemini
}

/// Local coaching context. External providers must project it to their approved scope.
public struct CoachingBriefRequest: Codable, Equatable, Sendable {
    public let scores: CoachPillarScores
    public let findings: [CorrelationFinding]
    public let gymROI: GymMembershipROI?
    public let userGoalNote: String

    public init(
        scores: CoachPillarScores,
        findings: [CorrelationFinding],
        gymROI: GymMembershipROI?,
        userGoalNote: String
    ) {
        self.scores = scores
        self.findings = findings
        self.gymROI = gymROI
        self.userGoalNote = userGoalNote
    }
}

/// Structured, ADHD-friendly response from any BYO AI coach backend.
public struct CoachingBriefResponse: Codable, Equatable, Sendable {
    public let headline: String
    public let oneNextAction: String
    public let explanation: String

    public init(headline: String, oneNextAction: String, explanation: String) {
        self.headline = headline
        self.oneNextAction = oneNextAction
        self.explanation = explanation
    }
}

/// Protocol boundary for Keychain secret storage (never UserDefaults).
public protocol SecretStoreProtocol: Sendable {
    func saveSecret(_ value: String, forKey key: String) async throws
    func readSecret(forKey key: String) async throws -> String?
    func deleteSecret(forKey key: String) async throws
}

/// Protocol boundary for API-key coaching providers.
public protocol CoachProviderProtocol: Sendable {
    var backendKind: CoachBackendKind { get }
    var dataCategories: Set<CoachDataCategory> { get }
    func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse
}

/// Scopes external coaching context and removes email addresses from text.
public struct PrivacyRedactor: Sendable {
    public init() {}

    public func redact(_ text: String) -> String {
        let emailPattern = #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#
        return text.replacingOccurrences(
            of: emailPattern,
            with: "[REDACTED_EMAIL]",
            options: .regularExpression
        )
    }

    func scoreBands(_ scores: CoachPillarScores) -> String {
        [
            "Physique: \(Self.band(for: scores.physique))",
            "Longevity: \(Self.band(for: scores.longevity))",
            "Strength: \(Self.band(for: scores.strength))",
            "Consistency: \(Self.band(for: scores.consistency))",
            "Readiness: \(Self.band(for: scores.readiness))",
        ].joined(separator: ", ")
    }

    private static func band(for score: Int) -> String {
        switch score {
        case ..<40: "low"
        case ..<70: "medium"
        default: "high"
        }
    }
}

/// User-controlled data categories that can be approved separately for each provider.
public enum CoachDataCategory: String, Codable, Hashable, Sendable {
    case scoreBands
    case correlations
    case goalNotes
    case gymROI
    case progressPhotos
    case trainingContext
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
