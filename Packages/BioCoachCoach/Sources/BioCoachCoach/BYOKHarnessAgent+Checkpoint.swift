import BioCoachDomain
public import Foundation

extension BYOKHarnessAgent {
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
        var model: String
        var messages: [BYOKHarnessMessage]
        var actions: [CoachToolActionRecord] = []
        var pendingCalls: [BYOKToolCall] = []
        var pendingAttachments: [CoachChatAttachment] = []
        var pendingAttachmentRefs: [String] = []
        var executingCall = false
        var reasoningSummary: String?
        var reply: CoachChatMessage?
        var appliedSteering: Set<UUID> = []
        var round = 0

        init(context: StepContext, messages: [BYOKHarnessMessage]) {
            platform = context.config.platform.rawValue
            model = context.config.model
            effort = context.config.reasoningEffort
            systemPrompt = context.systemPrompt
            self.messages = messages
            firstReplyFrame = messages.count
        }

        private static let privateReads: Set = [
            "get_apple_health_clinical_record", "get_apple_health_samples",
            "get_apple_health_series", "get_apple_health_recovery_metrics", "read_progress_photos",
            "get_coach_profile", "get_coach_health_records", "get_app_records", "get_calendar_conflicts",
            "research_topic", "web_search",
        ]

        var containsPrivateResults: Bool {
            actions.contains { Self.privateReads.contains($0.toolName) }
                || messages.contains {
                    if case let .toolResult(_, _, name, _) = $0 {
                        return Self.privateReads.contains(name)
                    }
                    return false
                }
        }

        func forPersistence() -> Self {
            var copy = self
            if containsPrivateResults {
                copy.messages = []
                // Changes stay listed so an interrupted reply can still show and undo them.
                copy.actions = actions.filter(\.isMutation)
                copy.pendingCalls = []
                copy.reasoningSummary = nil
                copy.reply = nil
                copy.executingCall = true
            }
            copy.pendingAttachments = []
            copy.pendingAttachmentRefs = []
            return copy
        }

        func transcript() throws -> Data? {
            // Keep sensitive source data in flight only. Future turns can reread connected sources.
            guard !containsPrivateResults else { return nil }
            return try JSONEncoder().encode(ModelTurnTranscript(
                platform: platform,
                model: model,
                frames: Array(messages.dropFirst(firstReplyFrame))
            ))
        }

        func resumeContext(
            config current: BYOKHarnessConfig,
            tools: [BYOKToolDefinition]
        ) throws -> StepContext {
            guard !executingCall, !containsPrivateResults else { throw BYOKCoachError.interruptedTool }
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
    }

    public static func checkpointAllowsDraft(_ data: Data) -> Bool {
        do {
            let state = try JSONDecoder().decode(Checkpoint.self, from: data)
            return !state.executingCall && !state.containsPrivateResults
        } catch {
            return false
        }
    }

    struct TurnHooks {
        let save: (@Sendable (Data) async throws -> Void)?
        let event: (@Sendable (BYOKTurnEvent) async -> Void)?
        let steering: (@Sendable () async -> [CoachChatMessage])?

        func checkpoint(_ state: Checkpoint) async throws {
            if let save {
                try await save(JSONEncoder().encode(state.forPersistence()))
            }
        }
    }
}
