public import BioCoachDomain
public import Foundation

extension BYOKHarnessAgent {
    public func savedActions(in checkpoint: Data) throws -> [CoachToolActionRecord] {
        try JSONDecoder().decode(Checkpoint.self, from: checkpoint).actions
    }

    public func appliedSteeringIDs(in checkpoint: Data) throws -> Set<UUID> {
        try JSONDecoder().decode(Checkpoint.self, from: checkpoint).appliedSteering
    }

    public static func emptyCheckpoint(platform: BYOKPlatform, model: String) throws -> Data {
        let config = BYOKHarnessConfig(platform: platform, model: model, apiKey: "placeholder")
        guard let url = config.endpointURL() else { throw BYOKCoachError.invalidEndpoint }
        let context = StepContext(config: config, url: url, systemPrompt: "", tools: [])
        return try JSONEncoder().encode(Checkpoint(context: context, messages: []))
    }

    struct ModelTurnTranscript: Codable {
        let platform: String
        let model: String
        let frames: [BYOKHarnessMessage]
    }

    struct Checkpoint: Codable {
        private let platform: String
        private let systemPrompt: String
        private let effort: BYOKReasoningEffort
        private let firstReplyFrame: Int
        private var model: String
        private(set) var messages: [BYOKHarnessMessage]
        private(set) var actions: [CoachToolActionRecord] = []
        var pendingCalls: [BYOKToolCall] = []
        var pendingAttachments: [CoachChatAttachment] = []
        var pendingAttachmentRefs: [String] = []
        var executingCall = false
        var reply: CoachChatMessage?
        var appliedSteering: Set<UUID> = []
        private(set) var round = 0

        init(context: StepContext, messages: [BYOKHarnessMessage]) {
            platform = context.config.platform.rawValue
            model = context.config.model
            effort = context.config.reasoningEffort
            systemPrompt = context.systemPrompt
            self.messages = messages
            firstReplyFrame = messages.count
        }

        func transcript() throws -> Data {
            try JSONEncoder().encode(ModelTurnTranscript(
                platform: platform,
                model: model,
                frames: Array(messages.dropFirst(firstReplyFrame))
            ))
        }

        func resumeContext(
            config current: BYOKHarnessConfig,
            tools: [BYOKToolDefinition]
        ) throws -> StepContext {
            guard !executingCall else { throw BYOKCoachError.interruptedTool }
            guard current.platform.rawValue == platform else { throw BYOKCoachError.invalidEndpoint }
            let config = BYOKHarnessConfig(
                platform: current.platform,
                model: model,
                apiKey: current.apiKey,
                reasoningEffort: effort
            )
            guard let url = config.endpointURL() else { throw BYOKCoachError.invalidEndpoint }
            return StepContext(config: config, url: url, systemPrompt: systemPrompt, tools: tools)
        }

        mutating func accept(_ turn: BYOKTurnResponse, context: StepContext) {
            model = context.config.model
            round += 1
            pendingCalls = turn.toolCalls
            messages.append(.assistant(text: turn.text, toolCalls: turn.toolCalls, rawParts: turn.rawParts))
        }

        mutating func steer(_ updates: [CoachChatMessage]) -> Bool {
            let new = updates.filter { appliedSteering.insert($0.id).inserted }
            guard !new.isEmpty else { return false }
            for call in pendingCalls {
                messages.append(.toolResult(
                    callID: call.id,
                    providerCallID: call.providerCallID,
                    name: call.name,
                    output: .object(["error": .string("Skipped because the user steered the turn.")])
                ))
            }
            pendingCalls.removeAll()
            flushPendingAttachments()
            messages.append(contentsOf: new.map {
                .user(BYOKHarnessAgent.datedPrompt($0.text, at: $0.createdAt), attachments: $0.attachments)
            })
            return true
        }

        mutating func record(_ outcome: BYOKToolExecutionOutcome, for call: BYOKToolCall) {
            actions.append(outcome.actionRecord)
            messages.append(.toolResult(
                callID: call.id,
                providerCallID: call.providerCallID,
                name: call.name,
                output: outcome.output
            ))
            if !outcome.attachments.isEmpty {
                pendingAttachmentRefs.append("\(outcome.attachments.count) from tool call \(call.id)")
                pendingAttachments.append(contentsOf: outcome.attachments)
            }
            pendingCalls.removeFirst()
            executingCall = false
            if pendingCalls.isEmpty {
                flushPendingAttachments()
            }
        }

        private mutating func flushPendingAttachments() {
            guard !pendingAttachments.isEmpty else { return }
            messages.append(.user(
                "Images supplied by Bio-Coach in tool-result order: "
                    + pendingAttachmentRefs.joined(separator: ", "),
                attachments: pendingAttachments
            ))
            pendingAttachments.removeAll()
            pendingAttachmentRefs.removeAll()
        }
    }

    struct TurnHooks {
        let save: (@Sendable (Data) async throws -> Void)?
        let event: (@Sendable (BYOKTurnEvent) async -> Void)?
        let steering: (@Sendable () async -> [CoachChatMessage])?

        func checkpoint(_ state: Checkpoint) async throws {
            if let save {
                try await save(JSONEncoder().encode(state))
            }
        }
    }

    @discardableResult
    func applySteering(state: inout Checkpoint, hooks: TurnHooks) async throws -> Bool {
        guard let updates = await hooks.steering?(), state.steer(updates) else { return false }
        try await hooks.checkpoint(state)
        return true
    }

    func drainPendingCalls(
        state: inout Checkpoint,
        executor: any BYOKHarnessToolExecutorProtocol,
        hooks: TurnHooks
    ) async throws {
        while let call = state.pendingCalls.first {
            try Task.checkCancellation()
            state.executingCall = true
            try await hooks.checkpoint(state)
            await hooks.event?(.callingTool(name: call.name))
            let outcome = await executor.execute(call)
            state.record(outcome, for: call)
            try await hooks.checkpoint(state)
            await hooks.event?(.toolCompleted(outcome.actionRecord))
            try await applySteering(state: &state, hooks: hooks)
        }
    }

    func complete(
        state: inout Checkpoint,
        text: String,
        now: Date,
        hooks: TurnHooks
    ) async throws -> CoachChatMessage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let reply = try CoachChatMessage(
            role: .assistant,
            text: trimmed.isEmpty ? "Done." : trimmed,
            toolActions: state.actions,
            createdAt: now,
            modelTranscript: state.transcript()
        )
        state.reply = reply
        try await hooks.checkpoint(state)
        return reply
    }
}
