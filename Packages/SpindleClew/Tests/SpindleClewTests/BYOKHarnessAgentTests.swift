import Foundation
import SpindleClew
import SpindleDomain
import Testing

@Suite("BYOK-only multi-turn AI harness")
struct BYOKHarnessAgentTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Executes multi-round OpenAI tool calls, injects memories, and returns tool action summaries")
    func openAIToolCallingLoop() async throws {
        let toolCallReply = """
        {"choices":[{"message":{"role":"assistant","content":"","tool_calls":[{"id":"call_1",\
        "type":"function","function":{"name":"log_set",\
        "arguments":"{\\"exercise\\":\\"Bench Press\\",\\"load_kg\\":80,\\"reps\\":8}"}}]}}]}
        """
        let finalReply = """
        {"choices":[{"message":{"role":"assistant","content":"Logged 80 kg x 8 on Bench Press."}}]}
        """
        let transport = ScriptedHarnessTransport(responses: [toolCallReply, finalReply])
        let agent = BYOKHarnessAgent(transport: transport)
        let config = BYOKHarnessConfig(platform: .openAI, model: "gpt-5.4", apiKey: "sk-test-key")
        let memory = ClewMemoryNote(category: "goal", content: "Bench 100 kg", updatedAt: fixedDate)
        let input = BYOKHarnessTurnInput(
            config: config,
            history: [],
            memories: [memory],
            userPrompt: "Log 80x8 bench press",
            now: fixedDate
        )

        let reply = try await agent.runTurn(input, executor: StubHarnessExecutor())

        #expect(reply.role == .assistant)
        #expect(reply.text == "Logged 80 kg x 8 on Bench Press.")
        #expect(reply.toolActions.count == 1)
        #expect(reply.toolActions[0].toolName == "log_set")
        #expect(await transport.sentBodies.count == 2)
        let firstBody = try #require(await transport.sentBodies.first)
        #expect(String(data: firstBody, encoding: .utf8)?.contains("Bench 100 kg") == true)
    }

    @Test("Supports Anthropic tool_use and tool_result round trip")
    func anthropicToolCallingLoop() async throws {
        let toolUseReply = """
        {"content":[{"type":"tool_use","id":"toolu_1","name":"log_set",\
        "input":{"exercise":"Squat","load_kg":100,"reps":5}}]}
        """
        let finalReply = """
        {"content":[{"type":"text","text":"Saved 100 kg x 5 Squat."}]}
        """
        let transport = ScriptedHarnessTransport(responses: [toolUseReply, finalReply])
        let agent = BYOKHarnessAgent(transport: transport)
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .anthropic, apiKey: "sk-ant-test"),
            history: [],
            memories: [],
            userPrompt: "Log 100x5 squat",
            now: fixedDate
        )

        let reply = try await agent.runTurn(input, executor: StubHarnessExecutor())

        #expect(reply.text == "Saved 100 kg x 5 Squat.")
        #expect(reply.toolActions.count == 1)
    }

    @Test("Supports Gemini functionCall and functionResponse round trip")
    func geminiToolCallingLoop() async throws {
        let functionCallReply = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set",\
        "args":{"exercise":"Row","load_kg":60,"reps":10}}}]}}]}
        """
        let finalReply = """
        {"candidates":[{"content":{"parts":[{"text":"Logged 60 kg x 10 Row."}]}}]}
        """
        let transport = ScriptedHarnessTransport(responses: [functionCallReply, finalReply])
        let agent = BYOKHarnessAgent(transport: transport)
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, model: "models/gemini-2.5-pro", apiKey: "AIza-test"),
            history: [],
            memories: [],
            userPrompt: "Log 60x10 row",
            now: fixedDate
        )

        let reply = try await agent.runTurn(input, executor: StubHarnessExecutor())

        #expect(reply.text == "Logged 60 kg x 10 Row.")
        #expect(reply.toolActions.count == 1)
        let url = try #require(await transport.sentURLs.first)
        #expect(url.absoluteString.contains("gemini-2.5-pro:generateContent"))
    }

    @Test("Recovers from Gemini overload after a tool mutation")
    func geminiOverloadAfterToolCall() async throws {
        let toolReply = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{"exercise":"Row"}},
        "thoughtSignature":"signature"}]}}]}
        """
        let finalReply = #"{"candidates":[{"content":{"parts":[{"text":"Saved the set."}]}}]}"#
        let transport = ScriptedHarnessTransport(
            responses: [toolReply, "{}", finalReply],
            statuses: [200, 503, 200]
        )
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Log one set of rows",
            now: fixedDate
        )

        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in })
        let reply = try await agent.runTurn(input, executor: StubHarnessExecutor())

        #expect(reply.text == "Saved the set.")
        #expect(reply.toolActions.map(\.title) == ["Logged Row"])
    }

    @Test("Recovers a Gemini chat request after a dropped connection")
    func geminiConnectionLoss() async throws {
        let replyJSON = #"{"candidates":[{"content":{"parts":[{"text":"Reconnected"}]}}]}"#
        let transport = ScriptedHarnessTransport(responses: [replyJSON], firstError: .networkConnectionLost)
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in })

        let reply = try await agent.runTurn(geminiChatInput(), executor: StubHarnessExecutor())

        #expect(reply.text == "Reconnected")
    }

    @Test("Uses Gemini's retry delay for a free-tier minute limit")
    func geminiRateLimitHonorsProviderDelay() async throws {
        let rateLimit = """
        {"error":{"details":[{"@type":"type.googleapis.com/google.rpc.RetryInfo","retryDelay":"31.25s"},
        {"@type":"type.googleapis.com/google.rpc.QuotaFailure","violations":[{"quotaId":"GeneratePerMinute"}]}]}}
        """
        let finalReply = #"{"candidates":[{"content":{"parts":[{"text":"Recovered"}]}}]}"#
        let transport = ScriptedHarnessTransport(responses: [rateLimit, finalReply], statuses: [429, 200])
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { delay in
            #expect(delay == .seconds(31.25))
        })

        let reply = try await agent.runTurn(geminiChatInput(), executor: StubHarnessExecutor())

        #expect(reply.text == "Recovered")
    }

    @Test("Surfaces Gemini access and daily quota errors immediately", arguments: [403, 429])
    func geminiPermanentErrors(status: Int) async throws {
        let dailyLimit = """
        {"error":{"message":"Quota exhausted","details":[{"@type":"type.googleapis.com/google.rpc.QuotaFailure",
        "violations":[{"quotaId":"GenerateRequestsPerDayPerProjectPerModel-FreeTier"}]}]}}
        """
        let transport = ScriptedHarnessTransport(responses: [dailyLimit], statuses: [status])
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in
            Issue.record("Permanent failures must not wait for a retry")
        })

        await #expect(throws: BYOKClewError.providerRejected(
            statusCode: status,
            message: "Quota exhausted"
        )) {
            try await agent.runTurn(geminiChatInput(), executor: StubHarnessExecutor())
        }
    }

    @Test("Stops retrying persistent overload and honors a cooldown beyond the wait budget")
    func geminiRetryBudget() async {
        let busy = #"{"error":{"message":"Model busy"}}"#
        let success = #"{"candidates":[{"content":{"parts":[{"text":"Unexpected reply"}]}}]}"#
        let sustained = ScriptedHarnessTransport(
            responses: [busy, busy, busy, busy, success],
            statuses: [503, 503, 503, 503, 200]
        )
        let cooldown = ScriptedHarnessTransport(
            responses: [busy, success],
            statuses: [503, 200],
            retryAfter: "120"
        )
        for transport in [sustained, cooldown] {
            let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in })
            await #expect(throws: BYOKClewError.providerRejected(statusCode: 503, message: "Model busy")) {
                try await agent.runTurn(geminiChatInput(), executor: StubHarnessExecutor())
            }
        }
    }

    @Test("Gemini overload and timeouts fall back to a free model for the turn", arguments: [false, true])
    func geminiOverloadFallback(timesOut: Bool) async throws {
        let tool = #"{"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{}}}]}}]}"#
        let reply = """
        {"candidates":[{"content":{"parts":[{"text":"Saved."}]}}],
        "usageMetadata":{"promptTokenCount":5000,"cachedContentTokenCount":4200}}
        """
        let transport = ScriptedHarnessTransport(
            responses: timesOut ? [tool, reply] : ["{}", "{}", "{}", "{}", tool, reply],
            statuses: timesOut ? [] : [503, 503, 503, 503, 200, 200],
            timedOutModel: timesOut ? "gemini-3.5-flash-lite" : nil
        )
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in })
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key", reasoningEffort: .high),
            history: [],
            memories: [],
            userPrompt: "Save a set",
            now: fixedDate,
            availableGeminiModels: [
                "gemini-4-neon", "gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-3.1-flash-lite",
            ]
        )

        let (events, continuation) = AsyncStream<BYOKTurnEvent>.makeStream()
        let result = try await agent.runTurn(
            input, executor: StubHarnessExecutor(), onEvent: { _ = continuation.yield($0) }
        )
        continuation.finish()
        var received: [BYOKTurnEvent] = []
        for await event in events {
            received.append(event)
        }

        #expect(received.contains(.switchedModel("gemini-3.1-flash-lite")))
        #expect(received.contains(.cacheUsage(
            model: "gemini-3.1-flash-lite",
            promptTokens: 5000,
            cachedTokens: 4200
        )))
        #expect(result.text == "Saved.")
        #expect(result.toolActions.count == 1)
        let urls = await transport.sentURLs
        #expect(urls.first?.path.hasSuffix("/gemini-3.5-flash-lite:generateContent") == true)
        #expect(urls.suffix(2).allSatisfy { $0.path.hasSuffix("/gemini-3.1-flash-lite:generateContent") })
        let lastData = try #require(await transport.sentBodies.last)
        let lastBody = try JSONDecoder().decode(BYOKJSONValue.self, from: lastData)
        let thinking = lastBody.objectValue?["generationConfig"]?.objectValue?["thinkingConfig"]?.objectValue
        #expect(thinking?["thinkingLevel"]?.stringValue == "HIGH")
    }

    @Test("Gemini follow-up preserves its system, tools, and prior user prefix")
    func geminiStablePrefix() async throws {
        let response = #"{"candidates":[{"content":{"parts":[{"text":"First reply"}]}}]}"#
        let transport = ScriptedHarnessTransport(responses: [response, response])
        let agent = BYOKHarnessAgent(transport: transport)
        let first = geminiChatInput()
        let reply = try await agent.runTurn(first, executor: StubHarnessExecutor())
        let user = ClewChatMessage(role: .user, text: first.userPrompt, createdAt: fixedDate)
        let followUp = BYOKHarnessTurnInput(
            config: first.config,
            history: [user, reply],
            memories: [],
            userPrompt: "What about tomorrow?",
            now: fixedDate.addingTimeInterval(60)
        )
        _ = try await agent.runTurn(followUp, executor: StubHarnessExecutor())

        let bodies = await transport.sentBodies
        let firstBody = try JSONDecoder().decode(BYOKJSONValue.self, from: #require(bodies.first))
        let secondBody = try JSONDecoder().decode(BYOKJSONValue.self, from: #require(bodies.last))
        let old = try #require(firstBody.objectValue)
        let updated = try #require(secondBody.objectValue)
        #expect(old["systemInstruction"] == updated["systemInstruction"])
        #expect(old["tools"] == updated["tools"])
        #expect(old["contents"]?.arrayValue?.first == updated["contents"]?.arrayValue?.first)
        #expect(old["contents"]?.arrayValue?.first != updated["contents"]?.arrayValue?.last)
    }

    private func geminiChatInput() -> BYOKHarnessTurnInput {
        BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Hello",
            now: fixedDate
        )
    }
}

extension BYOKHarnessAgentTests {
    @Test("Waits longer after a rate limit than after a server error", arguments: [(429, 5.0), (503, 2.0)])
    func geminiRetryWait(status: Int, seconds: Double) async throws {
        let finalReply = #"{"candidates":[{"content":{"parts":[{"text":"Recovered"}]}}]}"#
        let transport = ScriptedHarnessTransport(responses: ["{}", finalReply], statuses: [status, 200])
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { delay in
            #expect(delay >= .seconds(seconds) && delay <= .seconds(seconds * 1.25))
        })

        let reply = try await agent.runTurn(geminiChatInput(), executor: StubHarnessExecutor())

        #expect(reply.text == "Recovered")
    }
}

private actor ScriptedHarnessTransport: ClewHTTPTransport {
    private var responses: [String]
    private var statuses: [Int]
    private let retryAfter: String?
    private var firstError: URLError.Code?
    private let timedOutModel: String?
    private(set) var sentBodies: [Data] = []
    private(set) var sentURLs: [URL] = []

    init(
        responses: [String],
        statuses: [Int] = [],
        retryAfter: String? = nil,
        firstError: URLError.Code? = nil,
        timedOutModel: String? = nil
    ) {
        self.responses = responses
        self.statuses = statuses
        self.retryAfter = retryAfter
        self.firstError = firstError
        self.timedOutModel = timedOutModel
    }

    func send(_ request: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        sentBodies.append(request.body)
        sentURLs.append(request.url)
        if let timedOutModel, request.url.path.hasSuffix("/\(timedOutModel):generateContent") {
            throw URLError(.timedOut)
        }
        if let firstError {
            self.firstError = nil
            throw URLError(firstError)
        }
        let next = responses.isEmpty ? "{}" : responses.removeFirst()
        let status = statuses.isEmpty ? 200 : statuses.removeFirst()
        return ClewHTTPResponse(statusCode: status, body: Data(next.utf8), retryAfter: retryAfter)
    }
}

private struct StubHarnessExecutor: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        [
            BYOKToolDefinition(
                name: "log_set",
                description: "Log a strength set",
                parameters: .object([
                    "type": .string("object"),
                    "properties": .object(["exercise": .object(["type": .string("string")])]),
                ])
            ),
        ]
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let exercise = call.arguments["exercise"]?.stringValue ?? "Exercise"
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "exercise": .string(exercise)]),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: "Logged \(exercise)",
                detail: "Saved via tool",
                isMutation: true
            )
        )
    }
}
