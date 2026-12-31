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

        return try await generateReply(
            state: &state,
            context: &context,
            input: input,
            executor: executor,
            hooks: hooks
        )
    }

    private func generateReply(
        state: inout Checkpoint,
        context: inout StepContext,
        input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol,
        hooks: TurnHooks
    ) async throws -> CoachChatMessage {
        while state.round < maxToolRounds || !state.pendingCalls.isEmpty {
            try await applySteering(state: &state, hooks: hooks)
            try await drainPendingCalls(state: &state, executor: executor, hooks: hooks)
            guard state.round < maxToolRounds else { break }
            await hooks.event?(.thinking)
            let turn = try await sendStepWithFallback(
                context: &context,
                availableModels: state.round == 0 ? input.availableGeminiModels : [],
                messages: state.messages,
                recordedActions: state.actions,
                onEvent: hooks.event
            )
            state.accept(turn, context: context)
            let questionCalls = turn.toolCalls.filter { $0.name == "ask_user" }
            // A question ends the turn, so calls sent beside it would be dropped without a trace.
            let question = Self.question(from: turn.toolCalls)
            if !questionCalls.isEmpty, question == nil {
                state
                    .rejectPendingCalls(
                        message: "No calls ran. Run other actions first, then send one ask_user call alone."
                    )
                try await hooks.checkpoint(state)
                continue
            }
            if turn.toolCalls.isEmpty || question != nil {
                await hooks.event?(.replying)
                if state.round < maxToolRounds, try await applySteering(state: &state, hooks: hooks) {
                    continue
                }
                return try await complete(
                    state: &state, text: turn.text, now: input.now, hooks: hooks, question: question
                )
            }
            try await hooks.checkpoint(state)
        }
        await hooks.event?(.replying)
        return try await complete(
            state: &state,
            text: "I reached the tool limit before finishing. Check the recorded actions before continuing.",
            now: input.now,
            hooks: hooks
        )
    }

    private static func question(from calls: [BYOKToolCall]) -> CoachQuestion? {
        guard
            calls.count == 1, let call = calls.first, call.name == "ask_user",
            let raw = call.arguments["question"]?.stringValue,
            !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            raw.count <= 400
        else { return nil }
        let options = (call.arguments["options"]?.arrayValue ?? []).compactMap(\.stringValue)
        return CoachQuestion(
            prompt: raw,
            options: Array(options.filter { !$0.isEmpty && $0.count <= 120 }.prefix(5))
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
