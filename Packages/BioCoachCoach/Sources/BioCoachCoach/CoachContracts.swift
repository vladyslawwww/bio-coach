import BioCoachAnalytics
public import BioCoachDomain
import Foundation

/// Supported BYO-Sub / BYOK AI coaching backends.
public enum CoachBackendKind: String, Codable, Sendable {
    case appleFoundationModels
    case byokAnthropic
    case byokOpenAI
    case byokGemini
    case macCompanionBridge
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

/// Protocol boundary for BYOK / MacBridge / on-device coaching engines.
public protocol CoachProviderProtocol: Sendable {
    var backendKind: CoachBackendKind { get }
    func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse
}

/// Strips obvious personal identifiers (emails, phone numbers) before external LLM calls.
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
        redact([
            "Physique: \(band(scores.physique))",
            "Longevity: \(band(scores.longevity))",
            "Strength: \(band(scores.strength))",
            "Consistency: \(band(scores.consistency))",
            "Readiness: \(band(scores.readiness))",
        ].joined(separator: ", "))
    }

    private func band(_ score: Int) -> String {
        switch score {
        case ..<40: "low"
        case ..<70: "medium"
        default: "high"
        }
    }
}
