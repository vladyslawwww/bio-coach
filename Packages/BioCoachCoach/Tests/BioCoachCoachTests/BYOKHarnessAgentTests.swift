import BioCoachCoach
import BioCoachDomain
import Foundation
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
        let memory = CoachMemoryNote(category: "goal", content: "Bench 100 kg", updatedAt: fixedDate)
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
            config: BYOKHarnessConfig(platform: .gemini, model: "gemini-2.5-pro", apiKey: "AIza-test"),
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
}

private actor ScriptedHarnessTransport: CoachHTTPTransport {
    private var responses: [String]
    private(set) var sentBodies: [Data] = []
    private(set) var sentURLs: [URL] = []

    init(responses: [String]) {
        self.responses = responses
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        sentBodies.append(request.body)
        sentURLs.append(request.url)
        let next = responses.isEmpty ? "{}" : responses.removeFirst()
        return CoachHTTPResponse(statusCode: 200, body: Data(next.utf8))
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
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Logged \(exercise)",
                detail: "Saved via tool",
                isMutation: true
            )
        )
    }
}
