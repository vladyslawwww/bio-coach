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

    public init(
        config: BYOKHarnessConfig,
        history: [CoachChatMessage],
        memories: [CoachMemoryNote],
        trainingStyle: TrainingStylePreferences? = nil,
        userPrompt: String,
        attachments: [CoachChatAttachment] = [],
        now: Date
    ) {
        self.config = config
        self.history = history
        self.memories = memories
        self.trainingStyle = trainingStyle
        self.userPrompt = userPrompt
        self.attachments = attachments
        self.now = now
    }
}

/// Multi-turn BYOK-only AI chat harness executing read and write app tools over Keychain API keys.
public struct BYOKHarnessAgent: Sendable {
    private struct StepContext {
        let config: BYOKHarnessConfig
        let url: URL
        let systemPrompt: String
        let tools: [BYOKToolDefinition]
    }

    private let transport: any CoachHTTPTransport
    private let maxToolRounds: Int

    public init(transport: any CoachHTTPTransport, maxToolRounds: Int = 8) {
        self.transport = transport
        self.maxToolRounds = max(1, min(maxToolRounds, 12))
    }

    /// Runs a full assistant turn including multi-round tool calls and returns the persisted message.
    public func runTurn(
        _ input: BYOKHarnessTurnInput,
        executor: any BYOKHarnessToolExecutorProtocol,
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async throws -> CoachChatMessage {
        let context = try makeStepContext(input: input, tools: executor.toolDefinitions)
        var wireMessages = Self.initialWireMessages(
            history: input.history,
            prompt: input.userPrompt,
            attachments: input.attachments
        )
        var recordedActions: [CoachToolActionRecord] = []

        for _ in 0 ..< maxToolRounds {
            await onEvent?(.thinking)
            let turn = try await sendStepPreservingActions(
                context: context,
                messages: wireMessages,
                recordedActions: recordedActions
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
                trainingStyle: input.trainingStyle,
                now: input.now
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

    private func sendStepPreservingActions(
        context: StepContext,
        messages: [BYOKHarnessMessage],
        recordedActions: [CoachToolActionRecord]
    ) async throws -> BYOKTurnResponse {
        do {
            let body = try BYOKHarnessWireCodec.encodeRequestBody(
                config: context.config,
                systemPrompt: context.systemPrompt,
                messages: messages,
                tools: context.tools
            )
            let response = try await transport.send(CoachHTTPRequest(
                url: context.url,
                headers: context.config.platform.headers(apiKey: context.config.apiKey),
                body: body
            ))
            guard (200 ..< 300).contains(response.statusCode) else {
                throw BYOKCoachError.providerRejected(
                    statusCode: response.statusCode,
                    message: BYOKCoachError.extractProviderMessage(
                        from: response.body,
                        redacting: context.config.apiKey
                    )
                )
            }
            return try BYOKHarnessWireCodec.decodeResponse(
                platform: context.config.platform,
                data: response.body
            )
        } catch {
            let underlying = (error as? BYOKCoachError) ?? .requestFailed
            if !recordedActions.isEmpty {
                throw BYOKHarnessTurnError.failed(underlying: underlying, partialActions: recordedActions)
            }
            throw underlying
        }
    }

    private static func initialWireMessages(
        history: [CoachChatMessage],
        prompt: String,
        attachments: [CoachChatAttachment]
    ) -> [BYOKHarnessMessage] {
        var wire: [BYOKHarnessMessage] = history.suffix(24).map { message in
            switch message.role {
            case .user: .user(message.text, attachments: message.attachments)
            case .assistant: .assistant(text: message.text, toolCalls: [])
            }
        }
        wire.append(.user(prompt, attachments: attachments))
        return wire
    }
}
