public import BioCoachDomain

/// Controls optional provider reasoning / thinking depth.
public enum BYOKReasoningEffort: String, CaseIterable, Codable, Equatable, Sendable {
    case auto
    case low
    case medium
    case high

    public var displayName: String {
        switch self {
        case .auto: "Auto"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

/// Real-time agent lifecycle events emitted during a multi-round harness turn.
public enum BYOKTurnEvent: Equatable, Sendable {
    case thinking
    case retrying(attempt: Int)
    case switchedModel(String)
    case cacheUsage(model: String, promptTokens: Int, cachedTokens: Int)
    case callingTool(name: String)
    case toolCompleted(CoachToolActionRecord)
    case textDelta(String)
    case reasoningSummaryDelta(String)
    case replying
}

/// Metadata describing one model discovered from a BYOK provider or curated fallback catalog.
public struct BYOKModelDescriptor: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let displayName: String
    public let isFreeTierFriendly: Bool
    public let supportsThinking: Bool

    public init(
        id: String,
        displayName: String? = nil,
        isFreeTierFriendly: Bool = false,
        supportsThinking: Bool = true
    ) {
        self.id = id
        self.displayName = displayName ?? id
        self.isFreeTierFriendly = isFreeTierFriendly
        self.supportsThinking = supportsThinking
    }
}

/// Outcome of an automatic or manual BYOK provider connection and model-catalog check.
public struct BYOKConnectionCheckResult: Equatable, Sendable {
    public let isConnected: Bool
    public let latencyMs: Int
    public let discoveredModels: [BYOKModelDescriptor]
    public let summary: String
    public let detail: String?
    public let recommendedModel: String?

    public init(
        isConnected: Bool,
        latencyMs: Int,
        discoveredModels: [BYOKModelDescriptor],
        summary: String,
        detail: String? = nil,
        recommendedModel: String? = nil
    ) {
        self.isConnected = isConnected
        self.latencyMs = max(0, latencyMs)
        self.discoveredModels = discoveredModels
        self.summary = summary
        self.detail = detail
        self.recommendedModel = recommendedModel
    }
}
