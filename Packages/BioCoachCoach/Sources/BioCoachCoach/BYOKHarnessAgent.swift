public import BioCoachDomain
public import Foundation

/// Input context for a single multi-turn BYOK harness assistant turn.
public struct BYOKHarnessTurnInput: Sendable {
    public let config: BYOKHarnessConfig
    public let history: [CoachChatMessage]
    public let memories: [CoachMemoryNote]
    public let trainingStyle: TrainingStylePreferences?
    public let userPrompt: String
    public let attachments: [CoachChatAttachment]
    public let now: Date
    public let availableGeminiModels: [String]

    public init(
        config: BYOKHarnessConfig,
        history: [CoachChatMessage],
        memories: [CoachMemoryNote],
        trainingStyle: TrainingStylePreferences? = nil,
        userPrompt: String,
        attachments: [CoachChatAttachment] = [],
        now: Date,
        availableGeminiModels: [String] = []
    ) {
        self.config = config
        self.history = history
        self.memories = memories
        self.trainingStyle = trainingStyle
        self.userPrompt = userPrompt
        self.attachments = attachments
        self.now = now
        self.availableGeminiModels = availableGeminiModels
    }
}

/// Multi-turn BYOK-only AI chat harness executing read and write app tools over Keychain API keys.
public struct BYOKHarnessAgent: Sendable {
    let transport: any CoachHTTPTransport
    private let maxToolRounds: Int

    let waitForRetry: @Sendable (Duration) async throws -> Void

    public init(
        transport: any CoachHTTPTransport,
        maxToolRounds: Int = 8,
        waitForRetry: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.transport = transport
        self.waitForRetry = waitForRetry
        self.maxToolRounds = max(1, min(maxToolRounds, 12))
    }

    /// Runs a full assistant turn including multi-round tool calls and returns the persisted message.
    public func runTurn(
        _ input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol,
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async throws -> CoachChatMessage {
        var context = try makeStepContext(input: input, tools: executor.toolDefinitions)
        var wireMessages = Self.initialWireMessages(input)
        var recordedActions: [CoachToolActionRecord] = []

        for round in 0 ..< maxToolRounds {
            await onEvent?(.thinking)
            let turn = try await sendStepWithFallback(
                context: &context,
                availableModels: round == 0 ? input.availableGeminiModels : [],
                messages: wireMessages,
                recordedActions: recordedActions,
                onEvent: onEvent
            )
            if turn.toolCalls.isEmpty {
                await onEvent?(.replying)
                let text = turn.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return CoachChatMessage(
                    role: .assistant,
                    text: text.isEmpty ? "Done." : text,
                    toolActions: recordedActions,
                    createdAt: input.now
                )
            }
            wireMessages.append(.assistant(
                text: turn.text,
                toolCalls: turn.toolCalls,
                rawParts: turn.rawParts
            ))
            await executeToolCalls(
                turn.toolCalls,
                executor: executor,
                wireMessages: &wireMessages,
                recordedActions: &recordedActions,
                onEvent: onEvent
            )
        }
        return CoachChatMessage(
            role: .assistant,
            text: "I reached the tool limit before finishing. Check the recorded actions before continuing.",
            toolActions: recordedActions,
            createdAt: input.now
        )
    }

    private func makeStepContext(
        input: BYOKHarnessTurnInput,
        tools: [BYOKToolDefinition]
    ) throws -> StepContext {
        guard !input.config.apiKey.isEmpty, !input.config.apiKey.contains(where: \.isNewline) else {
            throw BYOKCoachError.missingKey
        }
        guard let url = input.config.endpointURL(), BYOKHarnessConfig.isAllowedHarnessHost(url) else {
            throw BYOKCoachError.invalidEndpoint
        }
        return StepContext(
            config: input.config,
            url: url,
            systemPrompt: BYOKHarnessSystemPrompt.build(
                memories: input.memories,
                trainingStyle: input.trainingStyle
            ),
            tools: tools
        )
    }

    private func executeToolCalls(
        _ calls: [BYOKToolCall],
        executor: any BYOKHarnessToolExecutorProtocol,
        wireMessages: inout [BYOKHarnessMessage],
        recordedActions: inout [CoachToolActionRecord],
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async {
        for call in calls {
            await onEvent?(.callingTool(name: call.name))
            let outcome = await executor.execute(call)
            recordedActions.append(outcome.actionRecord)
            await onEvent?(.toolCompleted(outcome.actionRecord))
            wireMessages.append(.toolResult(
                callID: call.id,
                providerCallID: call.providerCallID,
                name: call.name,
                output: outcome.output
            ))
        }
    }

    private static func initialWireMessages(_ input: BYOKHarnessTurnInput) -> [BYOKHarnessMessage] {
        let formatter = ISO8601DateFormatter()
        func datedPrompt(_ prompt: String, at date: Date) -> String {
            "Message timestamp: \(formatter.string(from: date))\n\n\(prompt)"
        }
        var wire: [BYOKHarnessMessage] = input.history.suffix(24).map { message in
            switch message.role {
            case .user:
                .user(datedPrompt(message.text, at: message.createdAt), attachments: message.attachments)
            case .assistant:
                .assistant(text: message.text, toolCalls: [])
            }
        }
        wire.append(.user(datedPrompt(input.userPrompt, at: input.now), attachments: input.attachments))
        return wire
    }
}
