import Foundation
import SpindleClew
import SpindleDomain
import Testing

@Suite("Clew changes survive interrupted replies")
struct BYOKActionRecoveryTests {
    private let input = BYOKHarnessTurnInput(
        config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
        history: [],
        memories: [],
        userPrompt: "Fix my last set",
        now: Date(timeIntervalSince1970: 1_798_600_000)
    )

    private static func step(_ names: String...) -> String {
        let calls = names.map { name in
            let args = name == "ask_user" ? #"{"question":"Which day?"}"# : "{}"
            return #"{"functionCall":{"name":"\#(name)","args":\#(args)}}"#
        }
        let parts = calls.joined(separator: ",")
        return #"{"candidates":[{"content":{"parts":[\#(parts)]},"finishReason":"STOP"}]}"#
    }

    @Test("A change made after a private read keeps its undo when the provider then fails")
    func changeSurvivesFailure() async throws {
        let saved = LastCheckpoint()
        let agent = BYOKHarnessAgent(
            transport: ScriptedReplies([Self.step("get_app_records"), Self.step("edit_set")]),
            waitForRetry: { _ in }
        )
        await #expect(throws: (any Error).self) {
            try await agent.runTurn(
                input, executor: RecordedTools(), resumeFrom: nil, saveCheckpoint: { await saved.keep($0) }
            )
        }
        let checkpoint = try #require(await saved.data)
        let actions = try agent.savedActions(in: checkpoint)
        #expect(actions.map(\.toolName) == ["edit_set"])
        #expect(actions.first?.undoPayload == "undo:edit_set")
        #expect(String(bytes: checkpoint, encoding: .utf8)?.contains("private reading") == false)
        #expect(!BYOKHarnessAgent.checkpointAllowsDraft(checkpoint))
    }

    @Test("Gemini gets its signed thoughts back unchanged, next to joined plain text")
    func signedThoughts() async throws {
        let signed = #"{"text":"Plan","thought":true,"thoughtSignature":"sig"}"#
        let call = #"{"functionCall":{"name":"edit_set","args":{}}}"#
        let first = """
        {"candidates":[{"content":{"parts":[\(signed),{"text":"One "},{"text":"moment."},\(call)]},
        "finishReason":"STOP"}]}
        """
        let transport = ScriptedReplies([first, Self.step("ask_user")])
        _ = try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: RecordedTools())
        let sent = try #require(await transport.bodies.last)
        let body = try JSONDecoder().decode(BYOKJSONValue.self, from: sent).objectValue
        let turns = body?["contents"]?.arrayValue ?? []
        let parts = turns.first { $0.objectValue?["role"]?.stringValue == "model" }?
            .objectValue?["parts"]?.arrayValue ?? []
        #expect(parts.count == 3)
        #expect(parts.first?.objectValue?["thoughtSignature"]?.stringValue == "sig")
        #expect(parts.dropFirst().first?.objectValue?["text"]?.stringValue == "One moment.")
    }

    @Test("A change requested beside a question is reported as not run")
    func changeBesideQuestion() async throws {
        let transport = ScriptedReplies([Self.step("log_set", "ask_user"), Self.step("ask_user")])
        let executor = RecordedTools()
        let reply = try await BYOKHarnessAgent(transport: transport).runTurn(input, executor: executor)
        #expect(await executor.calls.isEmpty)
        #expect(reply.question?.prompt == "Which day?")
        let bodies = await transport.bodies
        #expect(bodies.count == 2)
        let retry = try #require(bodies.last.flatMap { String(bytes: $0, encoding: .utf8) })
        #expect(retry.contains("No calls ran."))
    }

    @Test("A question may be 400 characters and an option 120, and longer options are left out")
    func questionLength() async throws {
        let prompt = String(repeating: "q", count: 400)
        let option = String(repeating: "o", count: 120)
        let args = #"{"question":"\#(prompt)","options":["\#(option)","\#(option)o",""]}"#
        let ask = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"ask_user","args":\(args)}}]},
        "finishReason":"STOP"}]}
        """
        let reply = try await BYOKHarnessAgent(transport: ScriptedReplies([ask]))
            .runTurn(input, executor: RecordedTools())
        #expect(reply.question == ClewQuestion(prompt: prompt, options: [option]))
    }
}

private actor LastCheckpoint {
    private(set) var data: Data?

    func keep(_ value: Data) {
        data = value
    }
}

private actor ScriptedReplies: ClewHTTPStreamingTransport {
    private var replies: [String]
    private(set) var bodies: [Data] = []

    init(_ replies: [String]) {
        self.replies = replies
    }

    func send(_: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        throw BYOKClewError.invalidResponse
    }

    func sendEvents(
        _ request: ClewHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> ClewHTTPResponse {
        bodies.append(request.body)
        guard !replies.isEmpty else { throw BYOKClewError.requestFailed }
        try await receive(Data(replies.removeFirst().utf8))
        return ClewHTTPResponse(statusCode: 200, body: Data())
    }
}

private actor RecordedTools: BYOKHarnessToolExecutorProtocol {
    nonisolated let toolDefinitions: [BYOKToolDefinition] = []
    private(set) var calls: [String] = []

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        calls.append(call.name)
        let isRead = call.name.hasPrefix("get_")
        return BYOKToolExecutionOutcome(
            output: .string("private reading"),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: call.name,
                detail: isRead ? "private reading" : "",
                isMutation: !isRead,
                undoPayload: isRead ? nil : "undo:\(call.name)"
            )
        )
    }
}
