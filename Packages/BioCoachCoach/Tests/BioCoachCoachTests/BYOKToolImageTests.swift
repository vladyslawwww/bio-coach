import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

struct BYOKToolImageTests {
    @Test("Tool-returned photos travel as native image content", arguments: BYOKPlatform.allCases)
    func forwardsToolImages(platform: BYOKPlatform) async throws {
        let transport = PhotoTurnTransport(platform: platform)
        let agent = BYOKHarnessAgent(transport: transport)
        let checkpoints = PhotoCheckpoints()
        let reply = try await agent.runTurn(
            BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(platform: platform, apiKey: "test"),
                history: [],
                memories: [],
                userPrompt: "Compare my progress photos",
                now: Date(timeIntervalSince1970: 1_760_000_000)
            ),
            executor: PhotoToolExecutor(),
            resumeFrom: nil,
            saveCheckpoint: { await checkpoints.record($0) }
        )

        try await assertProviderImages(transport.requests, platform: platform)
        #expect(reply.text == "Photo test-photo.")
        #expect(reply.attachments.isEmpty)
        try await assertNoPrivatePhoto(checkpoints.data)
    }

    private func assertProviderImages(_ requests: [Data], platform: BYOKPlatform) throws {
        #expect(requests.count == 2)
        let body = try JSONDecoder().decode(BYOKJSONValue.self, from: #require(requests.last))
        let user: BYOKJSONValue
        let image: BYOKJSONValue?
        switch platform {
        case .openAI:
            let messages = try #require(body.objectValue?["messages"]?.arrayValue)
            #expect(messages.dropLast().last?.objectValue?["role"]?.stringValue == "tool")
            user = try #require(messages.last)
            let content = try #require(user.objectValue?["content"]?.arrayValue)
            image = content.first { $0.objectValue?["type"]?.stringValue == "image_url" }
            #expect(image?.objectValue?["image_url"]?.objectValue?["url"]?
                .stringValue == "data:image/jpeg;base64,dGVzdA==")
        case .anthropic:
            user = try #require(body.objectValue?["messages"]?.arrayValue?.last)
            let blocks = try #require(user.objectValue?["content"]?.arrayValue)
            #expect(blocks.first?.objectValue?["type"]?.stringValue == "tool_result")
            image = blocks.first { $0.objectValue?["type"]?.stringValue == "image" }
            #expect(image?.objectValue?["source"]?.objectValue?["data"]?.stringValue == "dGVzdA==")
        case .gemini:
            user = try #require(body.objectValue?["contents"]?.arrayValue?.last)
            let parts = try #require(user.objectValue?["parts"]?.arrayValue)
            #expect(parts.first?.objectValue?["functionResponse"]?.objectValue?["name"]?
                .stringValue == "read_progress_photos")
            image = parts.first { $0.objectValue?["inlineData"] != nil }
            #expect(image?.objectValue?["inlineData"]?.objectValue?["data"]?.stringValue == "dGVzdA==")
        }
        #expect(user.objectValue?["role"]?.stringValue == "user")
    }

    private func assertNoPrivatePhoto(_ snapshots: [Data]) throws {
        let last = try #require(snapshots.last)
        #expect(!BYOKHarnessAgent.checkpointAllowsDraft(last))
        for saved in snapshots {
            let text = try #require(String(data: saved, encoding: .utf8))
            #expect(!text.contains("dGVzdA=="))
            #expect(!text.contains("test-photo"))
        }
    }
}

private actor PhotoCheckpoints {
    private(set) var data: [Data] = []

    func record(_ checkpoint: Data) {
        data.append(checkpoint)
    }
}

private struct PhotoToolExecutor: BYOKHarnessToolExecutorProtocol {
    let toolDefinitions = [
        BYOKToolDefinition(name: "read_progress_photos", description: "Read a photo", parameters: .object([
            "type": .string("object"),
            "properties": .object([:]),
        ])),
    ]

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["photo_id": .string("test-photo")]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Read photo",
                detail: "One photo"
            ),
            attachments: [CoachChatAttachment(mimeType: "image/jpeg", base64Data: "dGVzdA==")]
        )
    }
}

private actor PhotoTurnTransport: CoachHTTPTransport {
    let platform: BYOKPlatform
    private(set) var requests: [Data] = []

    init(platform: BYOKPlatform) {
        self.platform = platform
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        requests.append(request.body)
        let body = if requests.count == 1 {
            switch platform {
            case .openAI:
                #"{"choices":[{"message":{"tool_calls":[{"id":"photo","#
                    + #""function":{"name":"read_progress_photos","arguments":"{}"}}]}}]}"#
            case .anthropic:
                #"{"content":[{"type":"tool_use","id":"photo","name":"read_progress_photos","input":{}}]}"#
            case .gemini:
                #"{"candidates":[{"content":{"parts":[{"functionCall":{"name":"read_progress_photos","#
                    + #""args":{}}}]}}]}"#
            }
        } else {
            switch platform {
            case .openAI: #"{"choices":[{"message":{"content":"Photo test-photo."}}]}"#
            case .anthropic: #"{"content":[{"type":"text","text":"Photo test-photo."}]}"#
            case .gemini: #"{"candidates":[{"content":{"parts":[{"text":"Photo test-photo."}]}}]}"#
            }
        }
        return CoachHTTPResponse(statusCode: 200, body: Data(body.utf8))
    }
}
