import Foundation
import SpindleCoach
import SpindleDomain
import Testing

@Suite("Requests sent to the provider")
struct ProviderRequestTests {
    private let photo = CoachChatAttachment(mimeType: "image/jpeg", base64Data: "AA==")

    private func send(
        platform: BYOKPlatform = .anthropic,
        model: String? = nil,
        effort: BYOKReasoningEffort = .auto,
        history: [CoachChatMessage] = [],
        photosNow: Int = 0,
        steering: [CoachChatMessage] = []
    ) async throws -> (data: Data, events: [BYOKTurnEvent]) {
        let transport = RecordingStream(platform: platform)
        let (events, sink) = AsyncStream<BYOKTurnEvent>.makeStream()
        _ = try await BYOKHarnessAgent(transport: transport).runTurn(
            BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(
                    platform: platform, model: model, apiKey: "test", reasoningEffort: effort
                ),
                history: history,
                memories: [],
                userPrompt: "Now",
                attachments: Array(repeating: photo, count: photosNow),
                now: Date(timeIntervalSince1970: 0)
            ),
            executor: TwoTools(),
            queuedSteering: { steering },
            onEvent: { _ = sink.yield($0) }
        )
        sink.finish()
        return try await (#require(transport.bodies.first), events.reduce(into: []) { $0.append($1) })
    }

    private func object(_ data: Data) throws -> [String: BYOKJSONValue] {
        try #require(JSONDecoder().decode(BYOKJSONValue.self, from: data).objectValue)
    }

    private func history(_ count: Int, photos: Bool = false) -> [CoachChatMessage] {
        (0 ..< count).map { index in
            CoachChatMessage(
                role: index.isMultiple(of: 2) || photos ? .user : .assistant,
                text: "m\(index).",
                attachments: photos ? [photo] : [],
                createdAt: Date(timeIntervalSince1970: Double(index))
            )
        }
    }

    @Test("Marks the last tool, the system prompt and the conversation for caching")
    func cacheMarkers() async throws {
        let body = try await object(send().data)
        let marker = BYOKJSONValue.object(["type": .string("ephemeral")])
        #expect(body["cache_control"] == marker)
        #expect(body["system"]?.arrayValue?.first?.objectValue?["cache_control"] == marker)
        #expect(body["tools"]?.arrayValue?.map { $0.objectValue?["cache_control"] } == [nil, marker])
    }

    @Test("Equal requests are sent byte for byte the same", arguments: BYOKPlatform.allCases)
    func stableBytes(platform: BYOKPlatform) async throws {
        let first = try await send(platform: platform, history: history(6)).data
        for _ in 0 ..< 5 {
            #expect(try await send(platform: platform, history: history(6)).data == first)
        }
        let text = try #require(String(bytes: first, encoding: .utf8))
        let tool = try #require(text.range(of: "\"alpha\":"))
        #expect(text[tool.upperBound...].contains("\"beta\":"), "Schema keys are sorted")
    }

    @Test("Sends effort instead of a thinking budget", arguments: [BYOKReasoningEffort.low, .medium, .high])
    func effort(_ effort: BYOKReasoningEffort) async throws {
        let body = try await object(send(effort: effort).data)
        #expect(body["output_config"]?.objectValue?["effort"]?.stringValue == effort.rawValue)
        #expect(
            body["thinking"] == .object(["type": .string("adaptive")]),
            "4.6 to 4.8 think only when asked"
        )
    }

    @Test("Leaves effort out on Auto and on models that reject it")
    func effortOmitted() async throws {
        #expect(try await object(send().data)["output_config"] == nil)
        let old = try await send(model: "claude-haiku-4-5", effort: .high)
        #expect(try object(old.data)["output_config"] == nil)
        #expect(try object(old.data)["thinking"] == nil)
        let opus = try await object(send(model: "claude-opus-4-5", effort: .low).data)
        #expect(opus["output_config"]?.objectValue?["effort"]?.stringValue == "low")
        #expect(opus["thinking"] == nil, "It has effort but no adaptive thinking")
    }

    @Test("Reports cached, written and new input as the whole prompt")
    func usage() async throws {
        let events = try await send(model: "claude-sonnet-5-6").events
        #expect(events.contains(.cacheUsage(
            model: "claude-sonnet-5-6", promptTokens: 1000, cachedTokens: 900
        )))
    }

    @Test("The history starts 12 messages later at a time and keeps at least 24", arguments: [
        (10, 0), (24, 0), (35, 0), (36, 12), (47, 12), (48, 24),
    ])
    func historyWindow(total: Int, firstSent: Int) async throws {
        let data = try await send(history: history(total)).data
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.contains("m\(firstSent)."))
        #expect(firstSent == 0 || !text.contains("m\(firstSent - 1)."))
    }

    @Test("Only the two latest messages with photos resend them", arguments: [(0, 2, 2), (2, 3, 3)])
    func photos(now: Int, images: Int, notes: Int) async throws {
        let data = try await send(history: history(4, photos: true), photosNow: now).data
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.components(separatedBy: "\"image\"").count - 1 == images)
        #expect(text.components(separatedBy: "no longer attached").count - 1 == notes)
    }

    @Test("A photo added before the first answer counts toward the limit")
    func steeringPhoto() async throws {
        let steering = history(5, photos: true).suffix(1)
        let data = try await send(history: history(2, photos: true), steering: Array(steering)).data
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.components(separatedBy: "\"image\"").count - 1 == 2)
        #expect(text.components(separatedBy: "no longer attached").count - 1 == 1)
    }
}

private actor RecordingStream: CoachHTTPStreamingTransport {
    let platform: BYOKPlatform
    private(set) var bodies: [Data] = []

    init(platform: BYOKPlatform) {
        self.platform = platform
    }

    func send(_: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        throw BYOKCoachError.requestFailed
    }

    func sendEvents(
        _ request: CoachHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> CoachHTTPResponse {
        bodies.append(request.body)
        for event in events {
            try await receive(Data(event.utf8))
        }
        return CoachHTTPResponse(statusCode: 200, body: Data())
    }

    private var events: [String] {
        switch platform {
        case .anthropic: Self.anthropic
        case .openAI: [#"{"choices":[{"delta":{"content":"Ok"},"finish_reason":"stop"}]}"#, "[DONE]"]
        case .gemini: [#"{"candidates":[{"content":{"parts":[{"text":"Ok"}]},"finishReason":"STOP"}]}"#]
        }
    }

    private static let anthropic = [
        #"""
        {"type":"message_start","message":{"usage":{"input_tokens":40,
        "cache_read_input_tokens":900,"cache_creation_input_tokens":60}}}
        """#,
        #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":"Ok"}}"#,
        #"{"type":"content_block_stop","index":0}"#,
        #"{"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#,
        #"{"type":"message_stop"}"#,
    ]
}

private struct TwoTools: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        ["first", "second"].map { name in
            BYOKToolDefinition(name: name, description: "d", parameters: .object([
                "type": .string("object"),
                "properties": .object(Dictionary(uniqueKeysWithValues: ["alpha", "beta", "gamma", "delta"]
                        .map {
                            ($0, .object(["type": .string("string"), "description": .string($0)]))
                        })),
            ]))
        }
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .null, actionRecord: CoachToolActionRecord(toolName: call.name, title: "", detail: "")
        )
    }
}
