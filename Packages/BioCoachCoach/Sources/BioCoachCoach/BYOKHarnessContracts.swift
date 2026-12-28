public import BioCoachDomain
public import Foundation

/// Provider-agnostic JSON Schema tool definition exposed by the Bio-Coach harness.
public struct BYOKToolDefinition: Equatable, Sendable {
    public let name: String
    public let description: String
    public let parameters: BYOKJSONValue

    public init(name: String, description: String, parameters: BYOKJSONValue) {
        self.name = name
        self.description = description
        self.parameters = parameters
    }
}

/// Typed error thrown by `BYOKHarnessAgent` so partial committed tool actions keep Undo support.
public enum BYOKHarnessTurnError: Error, Equatable, Sendable {
    case failed(underlying: BYOKCoachError, partialActions: [CoachToolActionRecord])
}

/// A tool call requested by the BYOK model during a conversation turn.
public struct BYOKToolCall: Equatable, Sendable {
    public let id: String
    public let name: String
    public let arguments: [String: BYOKJSONValue]
    public let providerCallID: String?
    public let thoughtSignature: String?

    public init(
        id: String,
        name: String,
        arguments: [String: BYOKJSONValue],
        providerCallID: String? = nil,
        thoughtSignature: String? = nil
    ) {
        self.id = id
        self.name = name
        self.arguments = arguments
        self.providerCallID = providerCallID
        self.thoughtSignature = thoughtSignature
    }
}

/// Result returned from executing one harness tool against on-device app repositories.
public struct BYOKToolExecutionOutcome: Equatable, Sendable {
    public let output: BYOKJSONValue
    public let actionRecord: CoachToolActionRecord

    public init(output: BYOKJSONValue, actionRecord: CoachToolActionRecord) {
        self.output = output
        self.actionRecord = actionRecord
    }
}

/// One wire message in an active multi-turn BYOK tool-calling session.
public enum BYOKHarnessMessage: Equatable, Sendable {
    case user(String, attachments: [CoachChatAttachment] = [])
    case assistant(text: String, toolCalls: [BYOKToolCall], rawParts: [BYOKJSONValue]? = nil)
    case toolResult(callID: String, providerCallID: String? = nil, name: String, output: BYOKJSONValue)
}

/// Parsed single-step response from a BYOK chat completion endpoint.
public struct BYOKTurnResponse: Equatable, Sendable {
    public let text: String
    public let toolCalls: [BYOKToolCall]
    public let rawParts: [BYOKJSONValue]?

    public init(
        text: String,
        toolCalls: [BYOKToolCall] = [],
        rawParts: [BYOKJSONValue]? = nil
    ) {
        self.text = text
        self.toolCalls = toolCalls
        self.rawParts = rawParts
    }
}

/// Executes read and write tools against the live app state.
public protocol BYOKHarnessToolExecutorProtocol: Sendable {
    var toolDefinitions: [BYOKToolDefinition] { get }
    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome
}

/// Configuration for the user's BYOK API key, provider, and model.
public struct BYOKHarnessConfig: Equatable, Sendable {
    public let platform: BYOKPlatform
    public let model: String
    public let apiKey: String

    public init(platform: BYOKPlatform, model: String? = nil, apiKey: String) {
        let trimmedModel = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.platform = platform
        self.model = trimmedModel.isEmpty ? Self.defaultModel(for: platform) : trimmedModel
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func defaultModel(for platform: BYOKPlatform) -> String {
        switch platform {
        case .openAI: "gpt-5.4"
        case .anthropic: "claude-sonnet-4-6"
        case .gemini: "gemini-2.5-pro"
        }
    }

    public static func suggestedModels(for platform: BYOKPlatform) -> [String] {
        switch platform {
        case .openAI: ["gpt-5.4", "gpt-4.1", "gpt-4.1-mini"]
        case .anthropic: ["claude-sonnet-4-6", "claude-opus-4-6", "claude-haiku-4-5"]
        case .gemini: ["gemini-2.5-pro", "gemini-2.5-flash"]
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
            guard !safe.isEmpty else { return nil }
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
