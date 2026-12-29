import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

@Suite("BYOK provider diagnostics, live model discovery, and reasoning effort")
struct BYOKProviderDiagnosticsTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Discovers Gemini generateContent models and recommends free-tier model when selected is absent")
    func geminiLiveModelDiscoveryAndRecommendation() async {
        let payload = """
        {"models":[\
        {"name":"models/embedding-001","supportedGenerationMethods":["embedContent"]},\
        {"name":"models/gemini-4-neon","displayName":"Gemini 4 Neon",\
        "supportedGenerationMethods":["generateContent"]},\
        {"name":"models/gemini-3.5-flash-lite","displayName":"Gemini 3.5 Flash-Lite",\
        "supportedGenerationMethods":["generateContent"]},\
        {"name":"models/gemini-helium","displayName":"Gemini Helium",\
        "supportedGenerationMethods":["generateContent"]}]}
        """
        let transport = DiagnosticsTransport(status: 200, body: payload)
        let config = BYOKHarnessConfig(platform: .gemini, model: "gemini-2.5-pro", apiKey: "AIza-live")

        let result = await BYOKProviderDiagnostics.testConnection(config: config, transport: transport)

        #expect(result.isConnected)
        #expect(result.discoveredModels.map(\.id) == [
            "gemini-3.5-flash-lite",
            "gemini-helium",
            "gemini-4-neon",
        ])
        #expect(result.discoveredModels[0].isFreeTierFriendly)
        #expect(result.discoveredModels[1].isFreeTierFriendly)
        #expect(!result.discoveredModels[2].isFreeTierFriendly)
        #expect(result.recommendedModel == "gemini-3.5-flash-lite")
        let req = await transport.lastRequest
        #expect(req?.method == "GET")
        #expect(req?.headers["x-goog-api-key"] == "AIza-live")
    }

    @Test("Encodes thinkingLevel for Gemini 3/4 models")
    func geminiModernThinkingLevel() async throws {
        let thinking = try await captureGeminiThinkingConfig(model: "gemini-helium", effort: .medium)
        #expect(thinking["thinkingLevel"]?.stringValue == "MEDIUM")
        #expect(thinking["thinkingBudget"] == nil)
    }

    @Test("Encodes thinkingBudget for legacy Gemini 2.5 models")
    func geminiLegacyThinkingBudget() async throws {
        let thinking = try await captureGeminiThinkingConfig(model: "gemini-2.5-flash-lite", effort: .low)
        #expect(thinking["thinkingBudget"]?.intValue == 1024)
        #expect(thinking["thinkingLevel"] == nil)
    }

    @Test("Preserves valid OpenAI model ranked past 25th in live discovery")
    func preservesOpenAIModelBeyondTwentyFive() async {
        let items = (1 ... 26)
            .map { idx in
                let suffix = String(format: "%02d", idx)
                return #"{"id":"gpt-5.4-r\#(suffix)"}"#
            }
            .joined(separator: ",")
        let transport = DiagnosticsTransport(status: 200, body: #"{"data":[\#(items)]}"#)
        let config = BYOKHarnessConfig(platform: .openAI, model: "gpt-5.4-r01", apiKey: "sk-live")

        let result = await BYOKProviderDiagnostics.testConnection(config: config, transport: transport)

        #expect(result.isConnected)
        #expect(result.discoveredModels.count == 26)
        #expect(result.recommendedModel == nil)
    }

    @Test("Surfaces rejected API key in connection test and redacts secret")
    func connectionTestReportsAuthFailure() async {
        let errorJSON = #"{"error":{"message":"API key AIza-bad is not valid."}}"#
        let transport = DiagnosticsTransport(status: 400, body: errorJSON)
        let config = BYOKHarnessConfig(platform: .gemini, apiKey: "AIza-bad")

        let result = await BYOKProviderDiagnostics.testConnection(config: config, transport: transport)

        #expect(!result.isConnected)
        #expect(result.detail?.contains("[redacted]") == true)
        #expect(result.detail?.contains("AIza-bad") == false)
    }

    @Test("Emits live turn events during thinking and tool execution")
    func emitsLiveTurnEvents() async throws {
        let collector = EventCollector()
        let transport = DiagnosticsTransport(
            status: 200,
            body: #"{"candidates":[{"content":{"parts":[{"text":"Done"}]}}]}"#
        )
        let agent = BYOKHarnessAgent(transport: transport)
        _ = try await agent.runTurn(
            BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(platform: .gemini, apiKey: "AIza-live"),
                history: [],
                memories: [],
                userPrompt: "Hello",
                now: fixedDate
            ),
            executor: EmptyDiagnosticsExecutor()
        ) { event in
            await collector.append(event)
        }
        let events = await collector.events
        #expect(events == [.thinking, .replying])
    }

    private func captureGeminiThinkingConfig(
        model: String,
        effort: BYOKReasoningEffort
    ) async throws -> [String: BYOKJSONValue] {
        let reply = #"{"candidates":[{"content":{"parts":[{"text":"OK"}]}}]}"#
        let transport = DiagnosticsTransport(status: 200, body: reply)
        let agent = BYOKHarnessAgent(transport: transport)
        _ = try await agent.runTurn(
            BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(
                    platform: .gemini,
                    model: model,
                    apiKey: "AIza-live",
                    reasoningEffort: effort
                ),
                history: [],
                memories: [],
                userPrompt: "Plan",
                now: fixedDate
            ),
            executor: EmptyDiagnosticsExecutor()
        )
        let body = try #require(await transport.lastRequest?.body)
        let json = try JSONDecoder().decode(BYOKJSONValue.self, from: body)
        return try #require(
            json.objectValue?["generationConfig"]?.objectValue?["thinkingConfig"]?.objectValue
        )
    }
}

private actor DiagnosticsTransport: CoachHTTPTransport {
    let status: Int
    let body: String
    private(set) var lastRequest: CoachHTTPRequest?

    init(status: Int, body: String) {
        self.status = status
        self.body = body
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        lastRequest = request
        return CoachHTTPResponse(statusCode: status, body: Data(body.utf8))
    }
}

private actor EventCollector {
    private(set) var events: [BYOKTurnEvent] = []
    func append(_ event: BYOKTurnEvent) {
        events.append(event)
    }
}

private struct EmptyDiagnosticsExecutor: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        []
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object([:]),
            actionRecord: CoachToolActionRecord(toolName: call.name, title: call.name, detail: "ok")
        )
    }
}
