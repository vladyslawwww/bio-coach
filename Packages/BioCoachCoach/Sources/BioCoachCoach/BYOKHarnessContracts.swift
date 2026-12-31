public import BioCoachDomain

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
    case cancelled(partialActions: [CoachToolActionRecord])
    case failed(underlying: BYOKCoachError, partialActions: [CoachToolActionRecord])
}

/// A tool call requested by the BYOK model during a conversation turn.
public struct BYOKToolCall: Codable, Equatable, Sendable {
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
    public let attachments: [CoachChatAttachment]

    public init(
        output: BYOKJSONValue,
        actionRecord: CoachToolActionRecord,
        attachments: [CoachChatAttachment] = []
    ) {
        self.output = output
        self.actionRecord = actionRecord
        self.attachments = attachments
    }
}

/// One wire message in an active multi-turn BYOK tool-calling session.
public enum BYOKHarnessMessage: Codable, Equatable, Sendable {
    case user(String, attachments: [CoachChatAttachment] = [])
    case assistant(text: String, toolCalls: [BYOKToolCall], rawParts: [BYOKJSONValue]? = nil)
    case toolResult(callID: String, providerCallID: String? = nil, name: String, output: BYOKJSONValue)
}

/// Parsed single-step response from a BYOK chat completion endpoint.
public struct BYOKTurnResponse: Equatable, Sendable {
    public let text: String
    public let toolCalls: [BYOKToolCall]
    public let rawParts: [BYOKJSONValue]?
    let promptTokens: Int?
    let cachedTokens: Int

    public init(
        text: String,
        toolCalls: [BYOKToolCall] = [],
        rawParts: [BYOKJSONValue]? = nil
    ) {
        self.init(text: text, toolCalls: toolCalls, rawParts: rawParts, promptTokens: nil, cachedTokens: 0)
    }

    init(
        text: String,
        toolCalls: [BYOKToolCall],
        rawParts: [BYOKJSONValue]?,
        promptTokens: Int?,
        cachedTokens: Int
    ) {
        self.text = text
        self.toolCalls = toolCalls
        self.rawParts = rawParts
        self.promptTokens = promptTokens
        self.cachedTokens = cachedTokens
    }
}

/// Executes read and write tools against the live app state.
public protocol BYOKHarnessToolExecutorProtocol: Sendable {
    var toolDefinitions: [BYOKToolDefinition] { get }
    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome
    func allowsParallelRead(_ call: BYOKToolCall) -> Bool
}

public extension BYOKHarnessToolExecutorProtocol {
    func allowsParallelRead(_ call: BYOKToolCall) -> Bool {
        false
    }
}
