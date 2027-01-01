import Foundation
import SpindleCoach
import SpindleDomain
import Testing

@Suite("Claude's thinking between tool calls")
struct AnthropicThinkingTests {
    private static let thinking = [
        #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
        #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Plan"}}"#,
        #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"si"}}"#,
        #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"gned"}}"#,
        #"{"type":"content_block_stop","index":0}"#,
    ]
    private static let toolTurn = thinking + [
        #"""
        {"type":"content_block_start","index":1,
        "content_block":{"type":"tool_use","id":"t1","name":"look"}}
        """#,
        #"{"type":"content_block_delta","index":1,"delta":{"partial_json":"{\"day\":1}"}}"#,
        #"{"type":"content_block_stop","index":1}"#,
        #"{"type":"message_delta","delta":{"stop_reason":"tool_use"}}"#,
        #"{"type":"message_stop"}"#,
    ]
    private static let answer = [
        #"{"type":"message_start","message":{"usage":{"input_tokens":40,"cache_read_input_tokens":0}}}"#,
        #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":"Ok"}}"#,
        #"{"type":"content_block_stop","index":0}"#,
        #"""
        {"type":"message_delta","delta":{"stop_reason":"end_turn"},
        "usage":{"input_tokens":40,"cache_read_input_tokens":900,"cache_creation_input_tokens":60}}
        """#,
        #"{"type":"message_stop"}"#,
    ]
    private static let cutOff = thinking + [
        #"{"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#,
        #"{"type":"message_stop"}"#,
    ]

    private func run(
        _ transport: ScriptedStream,
        history: [CoachChatMessage] = [],
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)? = nil
    ) async throws -> CoachChatMessage {
        try await BYOKHarnessAgent(transport: transport).runTurn(
            BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(platform: .anthropic, model: nil, apiKey: "test"),
                history: history,
                memories: [],
                userPrompt: "Now",
                now: Date(timeIntervalSince1970: 0)
            ),
            executor: OneTool(),
            onEvent: onEvent
        )
    }

    private func assistantTypes(_ body: Data) throws -> [[String?]] {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: body)
        return (root.objectValue?["messages"]?.arrayValue ?? [])
            .compactMap(\.objectValue)
            .filter { $0["role"]?.stringValue == "assistant" }
            .map { ($0["content"]?.arrayValue ?? []).map { $0.objectValue?["type"]?.stringValue } }
    }

    @Test("Signed thinking goes back unchanged with the tool result, and not in the next turn")
    func replay() async throws {
        let transport = ScriptedStream([Self.toolTurn, Self.answer, Self.answer])
        let reply = try await run(transport)
        _ = try await run(transport, history: [reply])
        let bodies = await transport.bodies
        #expect(try assistantTypes(bodies[1]) == [["thinking", "tool_use"]])
        let sent = try #require(String(bytes: bodies[1], encoding: .utf8))
        #expect(sent.contains(#"{"signature":"signed","thinking":"Plan","type":"thinking"}"#))
        #expect(try assistantTypes(bodies[2]) == [["tool_use"], ["text"]])
    }

    @Test("A reply that ran out of room while thinking is an error, not an answer")
    func cutOffWhileThinking() async {
        await #expect(throws: BYOKCoachError.self) {
            try await run(ScriptedStream([Self.cutOff]))
        }
    }

    @Test("A reply cut off after visible text says so")
    func cutOffText() async throws {
        let events = Self.answer.map { $0.replacingOccurrences(of: "end_turn", with: "max_tokens") }
        let reply = try await run(ScriptedStream([events]))
        #expect(reply.text.hasPrefix("Ok\n[This reply was cut off"))
    }

    @Test("Later usage totals replace the opening ones")
    func finalUsage() async throws {
        let (events, sink) = AsyncStream<BYOKTurnEvent>.makeStream()
        _ = try await run(ScriptedStream([Self.answer])) { _ = sink.yield($0) }
        sink.finish()
        let model = BYOKHarnessConfig.defaultModel(for: .anthropic)
        let seen = await events.reduce(into: []) { $0.append($1) }
        #expect(seen.contains(.cacheUsage(model: model, promptTokens: 1000, cachedTokens: 900)))
    }
}

private actor ScriptedStream: CoachHTTPStreamingTransport {
    private var replies: [[String]]
    private(set) var bodies: [Data] = []

    init(_ replies: [[String]]) {
        self.replies = replies
    }

    func send(_: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        throw BYOKCoachError.requestFailed
    }

    func sendEvents(
        _ request: CoachHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> CoachHTTPResponse {
        bodies.append(request.body)
        guard !replies.isEmpty else { throw BYOKCoachError.requestFailed }
        for event in replies.removeFirst() {
            try await receive(Data(event.utf8))
        }
        return CoachHTTPResponse(statusCode: 200, body: Data())
    }
}

private struct OneTool: BYOKHarnessToolExecutorProtocol {
    let toolDefinitions = [
        BYOKToolDefinition(name: "look", description: "d", parameters: .object(["type": .string("object")])),
    ]

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .null, actionRecord: CoachToolActionRecord(toolName: call.name, title: "", detail: "")
        )
    }
}
