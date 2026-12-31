import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

@Suite("BYOK durable and streamed sessions")
struct BYOKSessionTests {
    private let input = BYOKHarnessTurnInput(
        config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
        history: [],
        memories: [],
        userPrompt: "Save a set",
        now: Date(timeIntervalSince1970: 1_798_600_000)
    )

    @Test("An interrupted stream publishes visible text and never executes an incomplete tool call")
    func incompleteStream() async throws {
        let wire = [
            #"{"candidates":[{"content":{"parts":[{"text":"Working "},{"text":"hidden","thought":true}]}}]}"#,
            #"{"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{}}}]}}]}"#,
        ]
        let transport = SessionStream(steps: [wire])
        let executor = SessionTool()
        let (events, sink) = AsyncStream<BYOKTurnEvent>.makeStream()
        await #expect(throws: BYOKCoachError.invalidResponse) {
            try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: executor) { event in
                sink.yield(event)
            }
        }
        sink.finish()
        var visible = ""
        var summary = ""
        for await event in events {
            if case let .textDelta(text) = event {
                visible += text
            } else if case let .reasoningSummaryDelta(text) = event {
                summary += text
            }
        }
        #expect(visible == "Working ")
        #expect(summary == "hidden")
        #expect(await executor.actions.isEmpty)
    }

    @Test("A saved tool result is continued after restart without executing it again")
    func resumeAfterAction() async throws {
        let first = SessionStream(steps: [[Self.toolCall]])
        let journal = SessionJournal()
        let executor = SessionTool()
        await #expect(throws: BYOKHarnessTurnError.self) {
            try await BYOKHarnessAgent(transport: first).runTurn(
                input,
                executor: executor,
                resumeFrom: nil,
                saveCheckpoint: { await journal.write($0) }
            )
        }
        let checkpoint = try #require(await journal.data)
        let second = SessionStream(steps: [[
            #"{"candidates":[{"content":{"parts":[{"text":"Saved "}]}}]}"#,
            #"{"candidates":[{"content":{"parts":[{"text":"the set"}]},"finishReason":"STOP"}]}"#,
        ]])
        let reply = try await BYOKHarnessAgent(transport: second).runTurn(
            input, executor: executor, resumeFrom: checkpoint, saveCheckpoint: nil
        )
        #expect(reply.text == "Saved the set")
        #expect(reply.toolActions.map(\.title) == ["Saved set"])
        #expect(await executor.actions == ["log_set"])
    }

    @Test("Steering received during generation skips the pending tool call and coalesces wire roles")
    func steeringSkipsPendingAction() async throws {
        let answer = #"{"candidates":[{"content":{"parts":[{"text":"Skipped"}]},"finishReason":"STOP"}]}"#
        let transport = SessionStream(steps: [[Self.toolCall], [answer]])
        let steering = CoachChatMessage(role: .user, text: "Stop logging.", createdAt: input.now)
        let journal = SessionJournal()
        let executor = SessionTool()
        let agent = BYOKHarnessAgent(transport: transport)
        let result = try await agent.runTurn(
            input,
            executor: executor,
            resumeFrom: nil,
            saveCheckpoint: { await journal.write($0) },
            queuedSteering: {
                await transport.hasDeliveredFirstResponse ? [steering] : []
            }
        )
        #expect(result.text == "Skipped")
        #expect(await executor.actions.isEmpty)
        let checkpoint = try #require(await journal.data)
        #expect(try agent.appliedSteeringIDs(in: checkpoint) == [steering.id])
        let secondBody = try #require(await transport.sentBodies.last)
        let json = try JSONDecoder().decode(BYOKJSONValue.self, from: secondBody)
        let contents = try #require(json.objectValue?["contents"]?.arrayValue)
        let roles = contents.compactMap { $0.objectValue?["role"]?.stringValue }
        #expect(roles == ["user", "model", "user"])
        let userParts = try #require(contents.last?.objectValue?["parts"]?.arrayValue)
        #expect(userParts.count == 2)
        #expect(userParts[0].objectValue?["functionResponse"] != nil)
        #expect(userParts[1].objectValue?["text"]?.stringValue?.contains("Message timestamp:") == true)
        #expect(userParts[1].objectValue?["text"]?.stringValue?.contains("Stop logging.") == true)
    }

    @Test("An uncertain tool write cannot be replayed after restart")
    func resumeAfterUnconfirmedAction() async throws {
        let journal = SessionJournal()
        let executor = SessionTool()
        let agent = BYOKHarnessAgent(transport: SessionStream(steps: [[Self.toolCall]]))
        await #expect(throws: CancellationError.self) {
            try await agent.runTurn(input, executor: executor, resumeFrom: nil, saveCheckpoint: { bytes in
                guard await executor.actions.isEmpty else { throw CancellationError() }
                await journal.write(bytes)
            })
        }
        let checkpoint = try #require(await journal.data)
        await #expect(throws: BYOKCoachError.interruptedTool) {
            try await agent.runTurn(input, executor: executor, resumeFrom: checkpoint, saveCheckpoint: nil)
        }
        #expect(await executor.actions == ["log_set"])
    }

    @Test("An agent question finishes the turn with structured options and does not execute a mutation")
    func questionTurn() async throws {
        let wire = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"ask_user",
        "args":{"question":"Which day works?","options":["Monday","Tuesday"]}}},
        {"functionCall":{"name":"log_set","args":{}}}]},"finishReason":"STOP"}]}
        """
        let executor = SessionTool()
        let reply = try await BYOKHarnessAgent(transport: SessionStream(steps: [[wire]]))
            .runTurn(input, executor: executor)
        #expect(reply.question == CoachQuestion(prompt: "Which day works?", options: ["Monday", "Tuesday"]))
        #expect(reply.text == "Which day works?")
        #expect(await executor.actions.isEmpty)
    }

    @Test("Independent reads overlap and their results preserve provider call order")
    func parallelReads() async throws {
        let wire = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"read_one","args":{}}},
        {"functionCall":{"name":"read_two","args":{}}}]},"finishReason":"STOP"}]}
        """
        let done = #"{"candidates":[{"content":{"parts":[{"text":"Done"}]},"finishReason":"STOP"}]}"#
        let executor = ConcurrentReadTools()
        let transport = SessionStream(steps: [[wire], [done]])
        let reply = try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: executor)
        #expect(await executor.overlapped)
        #expect(reply.toolActions.map(\.toolName) == ["read_one", "read_two"])
        let body = try #require(await transport.sentBodies.last)
        let json = try JSONDecoder().decode(BYOKJSONValue.self, from: body)
        let names = json.objectValue?["contents"]?.arrayValue?.last?.objectValue?["parts"]?.arrayValue?
            .compactMap { $0.objectValue?["functionResponse"]?.objectValue?["name"]?.stringValue }
        #expect(names == ["read_one", "read_two"])
    }

    private static let toolCall = """
    {"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{}},
    "thoughtSignature":"opaque"}]},"finishReason":"STOP"}]}
    """
}

private actor SessionStream: CoachHTTPStreamingTransport {
    private var steps: [[String]]
    private(set) var hasDeliveredFirstResponse = false
    private(set) var sentBodies: [Data] = []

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
        #expect(request.url.path.hasSuffix(":streamGenerateContent"))
        sentBodies.append(request.body)
        guard !steps.isEmpty else { throw BYOKCoachError.requestFailed }
        for chunk in steps.removeFirst() {
            try await receive(Data(chunk.utf8))
        }
        hasDeliveredFirstResponse = true
        return CoachHTTPResponse(statusCode: 200, body: Data())
    }
}

private actor SessionJournal {
    private(set) var data: Data?

    func write(_ value: Data) {
        data = value
    }
}

private actor SessionTool: BYOKHarnessToolExecutorProtocol {
    nonisolated let toolDefinitions: [BYOKToolDefinition] = []
    private(set) var actions: [String] = []

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        actions.append(call.name)
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Saved set", detail: "", isMutation: true
            )
        )
    }
}

private actor ConcurrentReadTools: BYOKHarnessToolExecutorProtocol {
    nonisolated let toolDefinitions: [BYOKToolDefinition] = []
    private var active = 0
    private(set) var overlapped = false

    nonisolated func allowsParallelRead(_ call: BYOKToolCall) -> Bool {
        true
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        active += 1
        defer { active -= 1 }
        for _ in 0 ..< 1000 {
            if active > 1 {
                overlapped = true
                break
            }
            if overlapped {
                break
            }
            await Task.yield()
        }
        return BYOKToolExecutionOutcome(
            output: .string(call.name),
            actionRecord: CoachToolActionRecord(toolName: call.name, title: call.name, detail: "")
        )
    }
}
