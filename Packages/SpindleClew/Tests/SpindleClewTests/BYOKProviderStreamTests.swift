import Foundation
import SpindleClew
import SpindleDomain
import Testing

struct BYOKProviderStreamTests {
    @Test(
        "OpenAI and Anthropic stream fragmented calls and visible answers",
        arguments: [BYOKPlatform.openAI, .anthropic]
    )
    func completesToolRound(platform: BYOKPlatform) async throws {
        let wire = Self.fixture(for: platform)
        let executor = FixtureTool()
        let (events, sink) = AsyncStream<BYOKTurnEvent>.makeStream()
        let reply = try await BYOKHarnessAgent(transport: FixtureStream(rounds: [wire.tool, wire.answer]))
            .runTurn(
                input(for: platform),
                executor: executor,
                onEvent: { _ = sink.yield($0) }
            )
        sink.finish()
        var visible = ""
        for await event in events {
            if case let .textDelta(text) = event {
                visible += text
            }
        }
        #expect(visible == "All set.")
        #expect(reply.text == "All set.")
        #expect(reply.toolActions.map(\.detail) == ["abc"])
    }

    @Test("An incomplete tool stream cannot start a mutation", arguments: [BYOKPlatform.openAI, .anthropic])
    func rejectsIncompleteToolStream(platform: BYOKPlatform) async {
        let wire = Self.fixture(for: platform)
        let executor = FixtureTool()
        var truncated = Array(wire.tool.dropLast())
        if platform == .anthropic {
            truncated = wire.tool.filter { !$0.contains("content_block_stop") }
        }
        await #expect(throws: BYOKClewError.invalidResponse) {
            try await BYOKHarnessAgent(transport: FixtureStream(rounds: [truncated])).runTurn(
                input(for: platform), executor: executor
            )
        }
        #expect(await executor.executed.isEmpty)
    }

    @Test("Calls run in the order the provider numbered them")
    func keepsCallOrder() async throws {
        let calls = (0 ..< 6).map { index in
            #"{"id":"tool-\#(index)","index":\#(index),"function":{"name":"save","#
                + #""arguments":"{\"value\":\"\#(index)\"}"}}"#
        }
        let round = [
            #"{"choices":[{"delta":{"tool_calls":[\#(calls.reversed().joined(separator: ","))]}}]}"#,
            #"{"choices":[{"delta":{},"finish_reason":"tool_calls"}]}"#,
            "[DONE]",
        ]
        let executor = FixtureTool()
        _ = try await BYOKHarnessAgent(transport: FixtureStream(rounds: [round, Self.openAI.answer]))
            .runTurn(input(for: .openAI), executor: executor)
        #expect(await executor.executed == ["0", "1", "2", "3", "4", "5"])
    }

    private func input(for platform: BYOKPlatform) -> BYOKHarnessTurnInput {
        BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: platform, apiKey: "test"),
            history: [],
            memories: [],
            userPrompt: "Save abc.",
            now: Date(timeIntervalSince1970: 1_798_600_000)
        )
    }

    private static func fixture(for platform: BYOKPlatform) -> (tool: [String], answer: [String]) {
        platform == .openAI ? openAI : anthropic
    }

    private static var openAI: (tool: [String], answer: [String]) {
        ([
            #"""
            {"choices":[{"delta":{"tool_calls":[{"id":"tool-1","index":0,
            "function":{"name":"save"}}]}}]}
            """#,
            #"""
            {"choices":[{"delta":{"tool_calls":[{"index":0,
            "function":{"arguments":"{\"value\":\"a"}}]}}]}
            """#,
            #"""
            {"choices":[{"delta":{"tool_calls":[{"index":0,
            "function":{"arguments":"bc\"}"}}]}}]}
            """#,
            #"{"choices":[{"delta":{},"finish_reason":"tool_calls"}]}"#,
            "[DONE]",
        ], [
            #"{"choices":[{"delta":{"content":"All "}}]}"#,
            #"{"choices":[{"delta":{"content":"set."},"finish_reason":"stop"}]}"#,
            "[DONE]",
        ])
    }

    private static var anthropic: (tool: [String], answer: [String]) {
        ([
            #"""
            {"type":"content_block_start","index":0,"content_block":{"type":"tool_use",
            "id":"tool-1","name":"save",
            "input":{}}}
            """#,
            #"""
            {"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta",
            "partial_json":"{\"value\":\"a"}}
            """#,
            #"""
            {"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta",
            "partial_json":"bc\"}"}}
            """#,
            #"{"type":"content_block_stop","index":0}"#,
            #"{"type":"message_delta","delta":{"stop_reason":"tool_use"}}"#,
            #"{"type":"message_stop"}"#,
        ], [
            #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":"All "}}"#,
            #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"se"}}"#,
            #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"t."}}"#,
            #"{"type":"content_block_stop","index":0}"#,
            #"{"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#,
            #"{"type":"message_stop"}"#,
        ])
    }
}

private actor FixtureStream: ClewHTTPStreamingTransport {
    var rounds: [[String]]

    init(rounds: [[String]]) {
        self.rounds = rounds
    }

    func send(_ request: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        throw BYOKClewError.invalidResponse
    }

    func sendEvents(
        _ request: ClewHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> ClewHTTPResponse {
        let body = try JSONDecoder().decode(BYOKJSONValue.self, from: request.body)
        #expect(body.objectValue?["stream"]?.boolValue == true)
        guard !rounds.isEmpty else { throw BYOKClewError.invalidResponse }
        for frame in rounds.removeFirst() {
            try await receive(Data(frame.utf8))
        }
        return ClewHTTPResponse(statusCode: 200, body: Data())
    }
}

private actor FixtureTool: BYOKHarnessToolExecutorProtocol {
    nonisolated let toolDefinitions: [BYOKToolDefinition] = []
    private(set) var executed: [String] = []

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let value = call.arguments["value"]?.stringValue ?? ""
        executed.append(value)
        return BYOKToolExecutionOutcome(
            output: .string(value),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: "Saved",
                detail: value,
                isMutation: true
            )
        )
    }
}
