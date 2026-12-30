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

    public func runTurn(
        _ input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol,
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async throws -> CoachChatMessage {
        try await runTurn(input, executor: executor, resumeFrom: nil, saveCheckpoint: nil, onEvent: onEvent)
    }

    /// Runs a full assistant turn including multi-round tool calls and returns the persisted message.
    public func runTurn(
        _ input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol,
        resumeFrom: Data?,
        saveCheckpoint: (@Sendable (Data) async throws -> Void)?,
        queuedSteering: (@Sendable () async -> [CoachChatMessage])? = nil,
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async throws -> CoachChatMessage {
        var context = try makeStepContext(input: input, tools: executor.toolDefinitions)
        var state = try resumeFrom.map { try JSONDecoder().decode(Checkpoint.self, from: $0) }
            ?? Checkpoint(context: context, messages: Self.initialWireMessages(input))
        if resumeFrom != nil {
            context = try state.resumeContext(config: input.config, tools: context.tools)
        }
        let hooks = TurnHooks(save: saveCheckpoint, event: onEvent, steering: queuedSteering)
        if let reply = state.reply {
            return reply
        }
        try await hooks.checkpoint(state)

        while state.round < maxToolRounds || !state.pendingCalls.isEmpty {
            try await applySteering(state: &state, hooks: hooks)
            try await drainPendingCalls(state: &state, executor: executor, hooks: hooks)
            guard state.round < maxToolRounds else { break }
            await onEvent?(.thinking)
            let turn = try await sendStepWithFallback(
                context: &context,
                availableModels: state.round == 0 ? input.availableGeminiModels : [],
                messages: state.messages,
                recordedActions: state.actions,
                onEvent: onEvent
            )
            state.accept(turn, context: context)
            if turn.toolCalls.isEmpty {
                await onEvent?(.replying)
                if state.round < maxToolRounds, try await applySteering(state: &state, hooks: hooks) {
                    continue
                }
                return try await complete(state: &state, text: turn.text, now: input.now, hooks: hooks)
            }
            try await hooks.checkpoint(state)
        }
        await onEvent?(.replying)
        return try await complete(
            state: &state,
            text: "I reached the tool limit before finishing. Check the recorded actions before continuing.",
            now: input.now,
            hooks: hooks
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
}
