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
        for await event in events {
            if case let .textDelta(text) = event {
                visible += text
            }
        }
        #expect(visible == "Working ")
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
