public import Foundation

/// Configuration for the user's BYOK API key, provider, model, and reasoning effort.
public struct BYOKHarnessConfig: Equatable, Sendable {
    public let platform: BYOKPlatform
    public let model: String
    public let apiKey: String
    public let reasoningEffort: BYOKReasoningEffort

    public init(
        platform: BYOKPlatform,
        model: String? = nil,
        apiKey: String,
        reasoningEffort: BYOKReasoningEffort = .auto
    ) {
        var trimmedModel = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if platform == .gemini, trimmedModel.hasPrefix("models/") {
            trimmedModel = String(trimmedModel.dropFirst("models/".count))
        }
        self.platform = platform
        self.model = trimmedModel.isEmpty ? Self.defaultModel(for: platform) : trimmedModel
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.reasoningEffort = reasoningEffort
    }

    public static func defaultModel(for platform: BYOKPlatform) -> String {
        switch platform {
        case .openAI: "gpt-6.1-sol"
        case .anthropic: "claude-sonnet-5-6"
        case .gemini: "gemini-3.5-flash-lite"
        }
    }

    public static func suggestedModels(for platform: BYOKPlatform) -> [String] {
        switch platform {
        case .openAI: ["gpt-6.1-sol", "gpt-6.3-astra", "gpt-6-luna", "gpt-5.4"]
        case .anthropic: ["claude-sonnet-5-6", "claude-opus-5-6", "claude-haiku-5-5", "claude-fable-5-2"]
        case .gemini:
            [
                "gemini-3.5-flash-lite",
                "gemini-helium",
                "gemini-3.8-flash",
                "gemini-4-hydrogen",
                "gemini-3.1-flash-lite",
                "gemini-4-neon",
            ]
        }
    }

    public static func modelsListURL(for platform: BYOKPlatform) -> URL? {
        switch platform {
        case .openAI: URL(string: "https://api.openai.com/v1/models")
        case .anthropic: URL(string: "https://api.anthropic.com/v1/models")
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100")
        }
    }

    public func endpointURL() -> URL? {
        switch platform {
        case .openAI:
            return URL(string: "https://api.openai.com/v1/chat/completions")
        case .anthropic:
            return URL(string: "https://api.anthropic.com/v1/messages")
        case .gemini:
            let safe = model.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." || $0 == "_" }
            guard !safe.isEmpty, safe == model else { return nil }
            let base = "https://generativelanguage.googleapis.com/v1beta/models"
            return URL(string: "\(base)/\(safe):generateContent")
        }
    }

    public static func isAllowedHarnessHost(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return [
            "api.openai.com",
            "api.anthropic.com",
            "generativelanguage.googleapis.com",
        ].contains(host)
    }
}
