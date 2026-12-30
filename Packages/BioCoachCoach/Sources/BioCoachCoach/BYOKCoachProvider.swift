public import Foundation

public struct CoachHTTPRequest: Sendable {
    public let url: URL
    public let method: String
    public let headers: [String: String]
    public let body: Data

    public init(url: URL, method: String = "POST", headers: [String: String], body: Data = Data()) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }

    public var authorization: String {
        headers["Authorization"] ?? ""
    }
}

public struct CoachHTTPResponse: Sendable {
    public let statusCode: Int
    public let body: Data
    public let retryAfter: String?

    public init(statusCode: Int, body: Data, retryAfter: String? = nil) {
        self.statusCode = statusCode
        self.body = body
        self.retryAfter = retryAfter
    }
}

public protocol CoachHTTPTransport: Sendable {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse
}

public enum BYOKCoachError: Error, Equatable, Sendable {
    case invalidEndpoint
    case missingKey
    case requestFailed
    case requestTimedOut
    case interruptedTool
    case providerRejected(statusCode: Int, message: String?)
    case invalidResponse
}

public enum BYOKPlatform: String, CaseIterable, Sendable {
    case openAI = "openai"
    case anthropic
    case gemini

    public var endpoint: String {
        switch self {
        case .openAI: "https://api.openai.com/v1/chat/completions"
        case .anthropic: "https://api.anthropic.com/v1/messages"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent"
        }
    }

    var backendKind: CoachBackendKind {
        switch self {
        case .openAI: .byokOpenAI
        case .anthropic: .byokAnthropic
        case .gemini: .byokGemini
        }
    }

    func headers(apiKey: String) -> [String: String] {
        switch self {
        case .openAI: ["Authorization": "Bearer \(apiKey)"]
        case .anthropic: ["x-api-key": apiKey, "anthropic-version": "2023-06-01"]
        case .gemini: ["x-goog-api-key": apiKey]
        }
    }
}

public struct BYOKCoachProvider: CoachProviderProtocol, ExerciseGenerationProviderProtocol {
    public var backendKind: CoachBackendKind {
        platform.backendKind
    }

    public var dataCategories: Set<CoachDataCategory> {
        [.scoreBands]
    }

    public var exerciseDataCategories: Set<CoachDataCategory> {
        [.trainingContext]
    }

    private let platform: BYOKPlatform
    private let apiKey: String
    private let transport: any CoachHTTPTransport

    public init(platform: BYOKPlatform, apiKey: String, transport: any CoachHTTPTransport) {
        self.platform = platform
        self.apiKey = apiKey
        self.transport = transport
    }

    public func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw BYOKCoachError.missingKey }
        guard !key.contains(where: \.isNewline), let url = URL(string: platform.endpoint) else {
            throw BYOKCoachError.invalidEndpoint
        }
        let context = PrivacyRedactor().scoreBands(request.scores).lowercased()
        let result = try await transport.sendProviderRequest(CoachHTTPRequest(
            url: url,
            headers: platform.headers(apiKey: key),
            body: platform.requestBody(context: context)
        ), platform: platform)
        guard (200 ..< 300).contains(result.statusCode) else { throw BYOKCoachError.requestFailed }
        let text = try platform.responseText(from: result.body)
        return try JSONDecoder().decode(CoachingBriefResponse.self, from: Data(text.utf8))
    }

    public func generateExercise(request: ExerciseGenerationRequest) async throws
        -> ExerciseGenerationProposal
    {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw BYOKCoachError.missingKey }
        guard !key.contains(where: \.isNewline), let url = URL(string: platform.endpoint) else {
            throw BYOKCoachError.invalidEndpoint
        }
        let context = [
            "Stimulus: \(request.stimulus.rawValue)",
            "Available equipment: \(request.availableEquipment.joined(separator: ", "))",
        ].joined(separator: "\n")
        let result = try await transport.sendProviderRequest(CoachHTTPRequest(
            url: url,
            headers: platform.headers(apiKey: key),
            body: platform.exerciseRequestBody(context: context)
        ), platform: platform)
        guard (200 ..< 300).contains(result.statusCode) else { throw BYOKCoachError.requestFailed }
        let text = try platform.responseText(from: result.body)
        return try JSONDecoder().decode(ExerciseGenerationProposal.self, from: Data(text.utf8))
    }
}

public struct OpenAICoachProvider: CoachProviderProtocol, ExerciseGenerationProviderProtocol {
    public let backendKind = CoachBackendKind.byokOpenAI
    public var dataCategories: Set<CoachDataCategory> {
        provider.dataCategories
    }

    public var exerciseDataCategories: Set<CoachDataCategory> {
        provider.exerciseDataCategories
    }

    private let provider: BYOKCoachProvider

    public init(apiKey: String, transport: any CoachHTTPTransport) {
        provider = BYOKCoachProvider(platform: .openAI, apiKey: apiKey, transport: transport)
    }

    public func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        try await provider.generateDailyBrief(request: request)
    }

    public func generateExercise(request: ExerciseGenerationRequest) async throws
        -> ExerciseGenerationProposal
    {
        try await provider.generateExercise(request: request)
    }
}
