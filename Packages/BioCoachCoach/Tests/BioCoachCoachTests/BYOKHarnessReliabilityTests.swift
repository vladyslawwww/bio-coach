import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

@Suite("BYOK harness cancellation and offline fast-fail")
struct BYOKHarnessReliabilityTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Preserves completed actions as cancellation instead of provider failure")
    func cancellationAfterToolCallIsNotProviderFailure() async {
        let toolReply = """
        {"candidates":[{"content":{"parts":[{"functionCall":{"name":"log_set","args":{"exercise":"Row"}}}]}}]}
        """
        let transport = ReliabilityTransport(firstResponse: toolReply, secondError: CancellationError())
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in })

        do {
            _ = try await agent.runTurn(geminiInput(), executor: ReliabilityExecutor())
            Issue.record("Expected cancellation error")
        } catch let BYOKHarnessTurnError.cancelled(actions) {
            #expect(actions.map(\.title) == ["Logged Row"])
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Fails fast without retry when offline")
    func geminiOfflineFailsFast() async {
        let transport = ReliabilityTransport(firstError: URLError(.notConnectedToInternet))
        let agent = BYOKHarnessAgent(transport: transport, waitForRetry: { _ in
            Issue.record("Offline errors must not retry")
        })
        await #expect(throws: BYOKCoachError.requestFailed) {
            try await agent.runTurn(geminiInput(), executor: ReliabilityExecutor())
        }
    }

    private func geminiInput() -> BYOKHarnessTurnInput {
        BYOKHarnessTurnInput(
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "test-key"),
            history: [],
            memories: [],
            userPrompt: "Hello",
            now: fixedDate
        )
    }
}

private actor ReliabilityTransport: CoachHTTPTransport {
    private let firstResponse: String?
    private let firstError: (any Error)?
    private let secondError: (any Error)?
    private var count = 0

    init(
        firstResponse: String? = nil,
        firstError: (any Error)? = nil,
        secondError: (any Error)? = nil
    ) {
        self.firstResponse = firstResponse
        self.firstError = firstError
        self.secondError = secondError
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        count += 1
        if count == 1 {
            if let firstError {
                throw firstError
            }
            return CoachHTTPResponse(statusCode: 200, body: Data((firstResponse ?? "{}").utf8))
        }
        if let secondError {
            throw secondError
        }
        return CoachHTTPResponse(statusCode: 200, body: Data("{}".utf8))
    }
}

private struct ReliabilityExecutor: BYOKHarnessToolExecutorProtocol {
    var toolDefinitions: [BYOKToolDefinition] {
        []
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let exercise = call.arguments["exercise"]?.stringValue ?? "Exercise"
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Logged \(exercise)",
                detail: "Saved via tool",
                isMutation: true
            )
        )
    }
}
