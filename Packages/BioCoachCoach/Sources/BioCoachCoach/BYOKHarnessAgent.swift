public import BioCoachDomain
public import Foundation

/// Input context for a single multi-turn BYOK harness assistant turn.
public struct BYOKHarnessTurnInput: Sendable {
    public let config: BYOKHarnessConfig
    public let history: [CoachChatMessage]
    public let memories: [CoachMemoryNote]
    public let userPrompt: String
    public let now: Date

    public init(
        config: BYOKHarnessConfig,
        history: [CoachChatMessage],
        memories: [CoachMemoryNote],
        userPrompt: String,
        now: Date
    ) {
        self.config = config
        self.history = history
        self.memories = memories
        self.userPrompt = userPrompt
        self.now = now
    }
}

/// Multi-turn BYOK-only AI chat harness executing read and write app tools over Keychain API keys.
public struct BYOKHarnessAgent: Sendable {
    private let transport: any CoachHTTPTransport
    private let maxToolRounds: Int

    public init(transport: any CoachHTTPTransport, maxToolRounds: Int = 8) {
        self.transport = transport
        self.maxToolRounds = max(1, min(maxToolRounds, 12))
    }

    /// Runs a full assistant turn including multi-round tool calls and returns the persisted message.
    public func runTurn(
        _ input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol
    ) async throws -> CoachChatMessage {
        guard !input.config.apiKey.isEmpty, !input.config.apiKey.contains(where: \.isNewline) else {
            throw BYOKCoachError.missingKey
        }
        guard let url = input.config.endpointURL(), BYOKHarnessConfig.isAllowedHarnessHost(url) else {
            throw BYOKCoachError.invalidEndpoint
        }
        let systemPrompt = Self.buildSystemPrompt(memories: input.memories, now: input.now)
        var wireMessages = Self.initialWireMessages(history: input.history, prompt: input.userPrompt)
        var recordedActions: [CoachToolActionRecord] = []

        for _ in 0 ..< maxToolRounds {
            let turn = try await sendStep(
                config: input.config,
                url: url,
                systemPrompt: systemPrompt,
                messages: wireMessages,
                tools: executor.toolDefinitions
            )
            if turn.toolCalls.isEmpty {
                let text = turn.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return CoachChatMessage(
                    role: .assistant,
                    text: text.isEmpty ? "Done." : text,
                    toolActions: recordedActions,
                    createdAt: input.now
                )
            }
            wireMessages.append(.assistant(text: turn.text, toolCalls: turn.toolCalls))
            for call in turn.toolCalls {
                let outcome = await executor.execute(call)
                recordedActions.append(outcome.actionRecord)
                wireMessages.append(.toolResult(callID: call.id, name: call.name, output: outcome.output))
            }
        }
        return CoachChatMessage(
            role: .assistant,
            text: "Completed tool updates. Ask me to continue if you want further changes.",
            toolActions: recordedActions,
            createdAt: input.now
        )
    }

    private func sendStep(
        config: BYOKHarnessConfig,
        url: URL,
        systemPrompt: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) async throws -> BYOKTurnResponse {
        let body = try BYOKHarnessWireCodec.encodeRequestBody(
            config: config,
            systemPrompt: systemPrompt,
            messages: messages,
            tools: tools
        )
        let response = try await transport.send(CoachHTTPRequest(
            url: url,
            headers: config.platform.headers(apiKey: config.apiKey),
            body: body
        ))
        guard (200 ..< 300).contains(response.statusCode) else {
            throw BYOKCoachError.requestFailed
        }
        return try BYOKHarnessWireCodec.decodeResponse(platform: config.platform, data: response.body)
    }

    private static func initialWireMessages(
        history: [CoachChatMessage],
        prompt: String
    ) -> [BYOKHarnessMessage] {
        var wire: [BYOKHarnessMessage] = history.suffix(24).map { message in
            switch message.role {
            case .user: .user(message.text)
            case .assistant: .assistant(text: message.text, toolCalls: [])
            }
        }
        wire.append(.user(prompt))
        return wire
    }

    static func buildSystemPrompt(memories: [CoachMemoryNote], now: Date) -> String {
        let isoDate = ISO8601DateFormatter().string(from: now)
        var lines: [String] = [
            "You are Bio-Coach, the user's personal strength training and health AI harness.",
            "Current timestamp: \(isoDate).",
            "You have full read and write access to on-device app data through your tools.",
            "Rules:",
            "- Always call read tools before answering data questions. Never invent numbers.",
            "- When asked to log, edit, delete, plan, or save anything, call the write tool directly.",
            "- Save durable user facts (goals, injuries, equipment, preferences) with save_memory.",
            "- Keep replies concise, direct, supportive, and free of fluff or guilt.",
        ]
        if !memories.isEmpty {
            lines.append("Remembered user context:")
            for note in memories.prefix(30) {
                lines.append("- [\(note.category)] \(note.content)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
