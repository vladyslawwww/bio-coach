import Foundation
import SpindleCoach
import SpindleDomain
import Testing

@Suite("BYOK harness edge cases, parallel tool batches, vision, and safety")
struct BYOKHarnessEdgeCaseTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Returns partial committed tool actions when a follow-up provider request fails with HTTP 503")
    func preservesPartialActionsOnProviderFailure() async {
        let toolCallReply = """
        {"choices":[{"message":{"role":"assistant","content":"","tool_calls":[{"id":"call_1",\
        "type":"function","function":{"name":"log_set",\
        "arguments":"{\\"exercise\\":\\"Bench Press\\",\\"load_kg\\":90,\\"reps\\":6}"}}]}}]}
        """
        let transport = StatusScriptedTransport(steps: [(200, toolCallReply), (503, "{}")])
        let agent = BYOKHarnessAgent(transport: transport)
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .openAI, model: "gpt-5.4", apiKey: "sk-test"),
            history: [],
            memories: [],
            userPrompt: "Log 90x6 bench",
            now: fixedDate
        )

        do {
            _ = try await agent.runTurn(input, executor: RecordingExecutor())
            Issue.record("Expected BYOKHarnessTurnError.failed")
        } catch let BYOKHarnessTurnError.failed(underlying, partialActions) {
            #expect(underlying == .providerRejected(statusCode: 503, message: nil))
            #expect(partialActions.count == 1)
            #expect(partialActions[0].undoPayload == "undo-1")
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Normalizes Gemini empty-object tools, nullable union types, and hides thought parts")
    func geminiSchemaNormalizationAndThoughtFiltering() async throws {
        let replyWithThought = """
        {"candidates":[{"content":{"parts":[\
        {"text":"internal chain of thought","thought":true},\
        {"text":"Ready to train."}]}}]}
        """
        let transport = StatusScriptedTransport(steps: [(200, replyWithThought)])
        let agent = BYOKHarnessAgent(transport: transport)
        let config = BYOKHarnessConfig(platform: .gemini, apiKey: "AIza-secret-key")
        #expect(config.model == "gemini-3.5-flash-lite")

        let reply = try await agent.runTurn(
            BYOKHarnessTurnInput(
                config: config,
                history: [],
                memories: [],
                userPrompt: "Status?",
                now: fixedDate
            ),
            executor: GeminiSchemaExecutor()
        )
        #expect(reply.text == "Ready to train.")

        let bodyData = try #require(await transport.sentBodies.first)
        let bodyJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: bodyData)
        let declarations = bodyJSON.objectValue?["tools"]?.arrayValue?.first?
            .objectValue?["functionDeclarations"]?.arrayValue ?? []
        #expect(declarations.count == 2)

        let emptyTool = try #require(declarations.first?.objectValue)
        #expect(emptyTool["name"]?.stringValue == "get_overview")
        #expect(emptyTool["parameters"] == nil)

        let nullableTool = try #require(declarations.last?.objectValue)
        let params = try #require(nullableTool["parameters"]?.objectValue)
        #expect(params["additionalProperties"] == nil)
        let refProp = try #require(params["properties"]?.objectValue?["reference"]?.objectValue)
        #expect(refProp["type"]?.stringValue == "string")
        #expect(refProp["nullable"]?.boolValue == true)
        let scoreProp = try #require(params["properties"]?.objectValue?["score"]?.objectValue)
        #expect(scoreProp["type"]?.stringValue == "number")
        #expect(scoreProp["nullable"] == nil)
    }

    @Test("Surfaces HTTP status and redacts API key from provider error messages")
    func geminiProviderErrorRedaction() async {
        let config = BYOKHarnessConfig(platform: .gemini, apiKey: "AIza-secret-key")
        let errorBody = """
        {"error":{"message":"Quota exceeded for key AIza-secret-key on free tier","details":[
        {"@type":"type.googleapis.com/google.rpc.QuotaFailure","violations":[{"quotaValue":"0"}]}]}}
        """
        let failingAgent = BYOKHarnessAgent(transport: StatusScriptedTransport(steps: [(429, errorBody)]))
        await #expect(throws: BYOKCoachError.providerRejected(
            statusCode: 429,
            message: "Quota exceeded for key [redacted] on free tier"
        )) {
            _ = try await failingAgent.runTurn(
                BYOKHarnessTurnInput(
                    config: config,
                    history: [],
                    memories: [],
                    userPrompt: "Hi",
                    now: fixedDate
                ),
                executor: RecordingExecutor()
            )
        }
    }

    @Test("Rejects malformed, null, missing, object, and whitespace OpenAI tool arguments")
    func rejectsMalformedOpenAIArguments() async {
        let argVariants = [
            #","arguments":"{not-valid-json""#,
            #","arguments":null"#,
            "",
            #","arguments":{"mood":3}"#,
            #","arguments":"   ""#,
        ]
        for fragment in argVariants {
            let body = """
            {"choices":[{"message":{"role":"assistant","content":"",\
            "tool_calls":[{"id":"c1","type":"function",\
            "function":{"name":"log_check_in"\(fragment)}}]}}]}
            """
            let transport = StatusScriptedTransport(steps: [(200, body)])
            let executor = RecordingExecutor()
            let agent = BYOKHarnessAgent(transport: transport)
            let input = BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(platform: .openAI, apiKey: "sk-test"),
                history: [],
                memories: [],
                userPrompt: "Check in",
                now: fixedDate
            )
            await #expect(throws: BYOKCoachError.invalidResponse) {
                _ = try await agent.runTurn(input, executor: executor)
            }
            #expect(await executor.callCount == 0)
        }
    }

    @Test("Combines Anthropic parallel tool results into one user message and encodes vision images")
    func anthropicParallelToolResultsAndVision() async throws {
        let parallel = """
        {"content":[\
        {"type":"tool_use","id":"toolu_a","name":"log_set","input":\
        {"exercise":"Bench","load_kg":80,"reps":6}},\
        {"type":"tool_use","id":"toolu_b","name":"log_set","input":\
        {"exercise":"Row","load_kg":70,"reps":8}}]}
        """
        let finalReply = #"{"content":[{"type":"text","text":"Both logged."}]}"#
        let transport = StatusScriptedTransport(steps: [(200, parallel), (200, finalReply)])
        let agent = BYOKHarnessAgent(transport: transport)
        let attachment = CoachChatAttachment(mimeType: "image/jpeg", base64Data: "AAAA")
        let style = TrainingStylePreferences(
            preferredRIR: 0,
            repRangeMin: 4,
            repRangeMax: 8,
            defaultRestSeconds: 180
        )
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .anthropic, apiKey: "sk-ant-test"),
            history: [],
            memories: [],
            trainingStyle: style,
            userPrompt: "Analyze photo and log",
            attachments: [attachment],
            now: fixedDate
        )

        let reply = try await agent.runTurn(input, executor: RecordingExecutor())
        #expect(reply.toolActions.count == 2)

        let bodies = await transport.sentBodies
        let firstJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: bodies[0])
        let systemText = firstJSON.objectValue?["system"]?.arrayValue?.first?
            .objectValue?["text"]?.stringValue ?? ""
        #expect(systemText.contains("RIR 0"))
        #expect(systemText.contains("4-8 reps"))
        #expect(systemText.contains("180s rest"))

        let firstUserBlocks = firstJSON.objectValue?["messages"]?.arrayValue?.first?
            .objectValue?["content"]?.arrayValue ?? []
        #expect(firstUserBlocks.contains { $0.objectValue?["type"]?.stringValue == "image" })

        let secondJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: bodies[1])
        let secondMessages = secondJSON.objectValue?["messages"]?.arrayValue ?? []
        #expect(secondMessages.count == 3)
        let toolTurnBlocks = secondMessages[2].objectValue?["content"]?.arrayValue ?? []
        #expect(toolTurnBlocks.count == 2)
    }

    @Test("Combines Gemini parallel functionResponses and preserves call IDs and thoughtSignature")
    func geminiParallelToolResultsAndThoughtSignature() async throws {
        let parallel = """
        {"candidates":[{"content":{"parts":[\
        {"text":"Checking lifts","thoughtSignature":"sig-text"},\
        {"thoughtSignature":"sig-1","functionCall":\
        {"id":"gc-1","name":"log_set","args":{"exercise":"Bench"}}},\
        {"thoughtSignature":"sig-2","functionCall":\
        {"id":"gc-2","name":"log_set","args":{"exercise":"Squat"}}}]}}]}
        """
        let finalReply = #"{"candidates":[{"content":{"parts":[{"text":"Done."}]}}]}"#
        let transport = StatusScriptedTransport(steps: [(200, parallel), (200, finalReply)])
        let agent = BYOKHarnessAgent(transport: transport)
        let attachment = CoachChatAttachment(mimeType: "image/jpeg", base64Data: "BBBB")
        let input = BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, model: "gemini-2.5-pro", apiKey: "AIza-test"),
            history: [],
            memories: [],
            userPrompt: "Check form",
            attachments: [attachment],
            now: fixedDate
        )

        _ = try await agent.runTurn(input, executor: RecordingExecutor())

        let bodies = await transport.sentBodies
        let secondJSON = try JSONDecoder().decode(BYOKJSONValue.self, from: bodies[1])
        let contents = secondJSON.objectValue?["contents"]?.arrayValue ?? []
        #expect(contents.count == 3)

        let userParts = contents[0].objectValue?["parts"]?.arrayValue ?? []
        #expect(userParts.contains { $0.objectValue?["inlineData"] != nil })

        let modelParts = contents[1].objectValue?["parts"]?.arrayValue ?? []
        #expect(modelParts.count == 3)
        #expect(modelParts[0].objectValue?["thoughtSignature"]?.stringValue == "sig-text")
        #expect(modelParts[1].objectValue?["thoughtSignature"]?.stringValue == "sig-1")
        #expect(modelParts[1].objectValue?["functionCall"]?.objectValue?["id"]?.stringValue == "gc-1")

        let responseParts = contents[2].objectValue?["parts"]?.arrayValue ?? []
        #expect(responseParts.count == 2)
        #expect(responseParts[0].objectValue?["functionResponse"]?.objectValue?["id"]?.stringValue == "gc-1")
        #expect(responseParts[1].objectValue?["functionResponse"]?.objectValue?["id"]?.stringValue == "gc-2")
    }

    @Test("Handles out-of-range and non-finite JSON numbers safely in intValue")
    func jsonIntValueOverflowSafety() {
        #expect(BYOKJSONValue.number(Double.nan).intValue == nil)
        #expect(BYOKJSONValue.number(Double.infinity).intValue == nil)
        #expect(BYOKJSONValue.number(1e30).intValue == nil)
        #expect(BYOKJSONValue.number(-1e30).intValue == nil)
        #expect(BYOKJSONValue.number(42.6).intValue == 43)
    }
}

private actor StatusScriptedTransport: CoachHTTPTransport {
    private var steps: [(Int, String)]
    private(set) var sentBodies: [Data] = []

    init(steps: [(Int, String)]) {
        self.steps = steps
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        sentBodies.append(request.body)
        let next = steps.isEmpty ? (200, "{}") : steps.removeFirst()
        return CoachHTTPResponse(statusCode: next.0, body: Data(next.1.utf8))
    }
}

private actor RecordingExecutor: BYOKHarnessToolExecutorProtocol {
    nonisolated var toolDefinitions: [BYOKToolDefinition] {
        []
    }

    private(set) var callCount = 0

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        callCount += 1
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Ran \(call.name)",
                detail: "ok",
                isMutation: true,
                undoPayload: "undo-\(callCount)"
            )
        )
    }
}

private struct GeminiSchemaExecutor: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        [
            BYOKToolDefinition(
                name: "get_overview",
                description: "No-arg read tool",
                parameters: .object(["type": .string("object"), "properties": .object([:])])
            ),
            BYOKToolDefinition(
                name: "set_competition_result",
                description: "Nullable arg tool",
                parameters: .object([
                    "type": .string("object"),
                    "additionalProperties": .bool(false),
                    "properties": .object([
                        "reference": .object([
                            "type": .array([.string("string"), .string("null")]),
                            "description": .string("Exact result key or null"),
                        ]),
                        "score": .object(["type": .array([.string("number"), .string("string")])]),
                    ]),
                ])
            ),
        ]
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(toolName: call.name, title: call.name, detail: "ok")
        )
    }
}
