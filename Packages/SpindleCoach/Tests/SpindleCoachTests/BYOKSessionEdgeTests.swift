import Foundation
import SpindleCoach
import SpindleDomain
import Testing

@Suite("BYOK session steering, streaming, and wire coalescing regressions")
struct BYOKSessionEdgeTests {
    private let now = Date(timeIntervalSince1970: 1_798_600_000)

    @Test("Steering on final tool-less round preserves reply and leaves steering unapplied")
    func steeringOnFinalRoundPreservesReply() async throws {
        let answer = """
        {"candidates":[{"content":{"parts":[{"text":"Final answer"}]},"finishReason":"STOP"}]}
        """
        let transport = EdgeStreamTransport(steps: [[answer]])
        let steering = CoachChatMessage(role: .user, text: "Late steering", createdAt: now)
        let journal = EdgeJournal()
        let agent = BYOKHarnessAgent(transport: transport, maxToolRounds: 1)
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Plan today",
            now: now
        )
        let reply = try await agent.runTurn(
            input,
            executor: EdgeToolExecutor(),
            resumeFrom: nil,
            saveCheckpoint: { await journal.write($0) },
            queuedSteering: { await transport.hasDelivered ? [steering] : [] }
        )
        #expect(reply.text == "Final answer")
        let checkpoint = try #require(await journal.data)
        #expect(try agent.appliedSteeringIDs(in: checkpoint).isEmpty)
    }

    @Test("Anthropic steering and user-branching coalesce adjacent user roles")
    func anthropicCoalescesAdjacentUserTurns() async throws {
        let toolUse = """
        {"content":[{"type":"tool_use","id":"toolu_1","name":"log_set","input":{}}]}
        """
        let finalReply = #"{"content":[{"type":"text","text":"Updated."}]}"#
        let transport = EdgeBufferedTransport(responses: [toolUse, finalReply])
        let steering = CoachChatMessage(role: .user, text: "Actually skip.", createdAt: now)
        let agent = BYOKHarnessAgent(transport: transport)
        let priorUser = CoachChatMessage(
            role: .user,
            text: "First prompt",
            createdAt: now.addingTimeInterval(-60)
        )
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .anthropic, apiKey: "sk-ant-test"),
            history: [priorUser],
            memories: [],
            userPrompt: "Second prompt",
            now: now
        )
        let reply = try await agent.runTurn(
            input,
            executor: EdgeToolExecutor(),
            resumeFrom: nil,
            saveCheckpoint: nil,
            queuedSteering: { await transport.requestCount >= 1 ? [steering] : [] }
        )
        #expect(reply.text == "Updated.")
        let bodies = await transport.sentBodies
        let firstJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: #require(bodies.first))
        let firstMessages = try #require(firstJSON.objectValue?["messages"]?.arrayValue)
        #expect(firstMessages.compactMap { $0.objectValue?["role"]?.stringValue } == ["user"])

        let secondJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: #require(bodies.last))
        let secondMessages = try #require(secondJSON.objectValue?["messages"]?.arrayValue)
        #expect(secondMessages.compactMap { $0.objectValue?["role"]?.stringValue } == [
            "user",
            "assistant",
            "user",
        ])
        let lastContent = try #require(secondMessages.last?.objectValue?["content"]?.arrayValue)
        #expect(lastContent.count == 2)
        #expect(lastContent[0].objectValue?["type"]?.stringValue == "tool_result")
        #expect(lastContent[1].objectValue?["type"]?.stringValue == "text")
        #expect(lastContent[1].objectValue?["text"]?.stringValue?.contains("Message timestamp:") == true)
    }

    @Test("An earlier question is sent back once, whether or not the reply already holds it", arguments: [
        ("Here is the plan.", "Here is the plan.\\n\\nWhich day?"), ("Which day?", "Which day?"),
    ])
    func earlierQuestionIsSentOnce(reply: String, sent: String) async throws {
        let transport = EdgeBufferedTransport(responses: [#"{"content":[{"type":"text","text":"Fine."}]}"#])
        let question = CoachQuestion(prompt: "Which day?", options: ["Monday", "Friday"])
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .anthropic, apiKey: "sk-ant-test"),
            history: [
                CoachChatMessage(role: .user, text: "Plan it", createdAt: now),
                CoachChatMessage(role: .assistant, text: reply, createdAt: now, question: question),
            ],
            memories: [],
            userPrompt: "Friday",
            now: now
        )
        _ = try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: EdgeToolExecutor())
        let body = try #require(await transport.sentBodies.first)
        let text = try #require(String(data: body, encoding: .utf8))
        #expect(text.contains("\"\(sent)\""))
    }

    @Test("Gemini text-only MAX_TOKENS stream completes and coalesces adjacent text parts")
    func geminiMaxTokensTextCompletesAndCoalescesParts() async throws {
        let chunks = [
            #"{"candidates":[{"content":{"parts":[{"text":"Part 1 "}]}}]}"#,
            #"{"candidates":[{"content":{"parts":[{"text":"Part 2"}]},"finishReason":"MAX_TOKENS"}]}"#,
        ]
        let transport = EdgeStreamTransport(steps: [chunks])
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Write a plan",
            now: now
        )
        let reply = try await BYOKHarnessAgent(transport: transport).runTurn(
            input,
            executor: EdgeToolExecutor()
        )
        #expect(reply.text == "Part 1 Part 2")
        let transcriptData = try #require(reply.modelTranscript)
        let text = try #require(String(data: transcriptData, encoding: .utf8))
        #expect(text.contains("Part 1 Part 2"))
    }

    @Test("Gemini MAX_TOKENS stream with a functionCall is rejected")
    func geminiMaxTokensWithToolCallFails() async {
        let chunks = [
            """
            {"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{}}}]},\
            "finishReason":"MAX_TOKENS"}]}
            """,
        ]
        let transport = EdgeStreamTransport(steps: [chunks])
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Log set",
            now: now
        )
        await #expect(throws: BYOKCoachError.invalidResponse) {
            try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: EdgeToolExecutor())
        }
    }
}

private actor EdgeStreamTransport: CoachHTTPStreamingTransport {
    private var steps: [[String]]
    private(set) var hasDelivered = false

    init(steps: [[String]]) {
        self.steps = steps
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        throw BYOKCoachError.invalidResponse
    }

    func sendEvents(
        _ request: CoachHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> CoachHTTPResponse {
        guard !steps.isEmpty else { throw BYOKCoachError.requestFailed }
        for chunk in steps.removeFirst() {
            try await receive(Data(chunk.utf8))
        }
        hasDelivered = true
        return CoachHTTPResponse(statusCode: 200, body: Data())
    }
}

private actor EdgeBufferedTransport: CoachHTTPTransport {
    private var responses: [String]
    private(set) var sentBodies: [Data] = []
    var requestCount: Int {
        sentBodies.count
    }

    init(responses: [String]) {
        self.responses = responses
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        sentBodies.append(request.body)
        let body = responses.isEmpty ? "{}" : responses.removeFirst()
        return CoachHTTPResponse(statusCode: 200, body: Data(body.utf8))
    }
}

private actor EdgeJournal {
    private(set) var data: Data?
    func write(_ value: Data) {
        data = value
    }
}

private struct EdgeToolExecutor: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        []
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(toolName: call.name, title: "Ran", detail: "")
        )
    }
}
