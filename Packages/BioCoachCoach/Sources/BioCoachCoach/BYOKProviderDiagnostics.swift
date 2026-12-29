import Foundation

/// Live model discovery and non-destructive connection health check for OpenAI, Anthropic, and Gemini.
public enum BYOKProviderDiagnostics {
    public static func curatedCatalog(for platform: BYOKPlatform) -> [BYOKModelDescriptor] {
        BYOKHarnessConfig.suggestedModels(for: platform).map { modelID in
            BYOKModelDescriptor(
                id: modelID,
                displayName: modelID,
                isFreeTierFriendly: isFreeTierFriendly(modelID: modelID, platform: platform),
                supportsThinking: true
            )
        }
    }

    public static func testConnection(
        config: BYOKHarnessConfig,
        transport: any CoachHTTPTransport
    ) async -> BYOKConnectionCheckResult {
        let start = Date()
        do {
            let models = try await fetchModels(
                platform: config.platform,
                apiKey: config.apiKey,
                transport: transport
            )
            let latency = Int((Date().timeIntervalSince(start) * 1000).rounded())
            let modelFound = models.isEmpty || models.contains { $0.id == config.model }
            let recommended = modelFound
                ? nil
                : (models.first(where: \.isFreeTierFriendly)?.id ?? models.first?.id)
            let countLabel = models.isEmpty ? "Ready" : "\(models.count) models"
            let summary = modelFound
                ? "Connected · \(latency) ms · \(countLabel)"
                : "Connected · \(config.model) unavailable"
            return BYOKConnectionCheckResult(
                isConnected: true,
                latencyMs: latency,
                discoveredModels: models.isEmpty ? curatedCatalog(for: config.platform) : models,
                summary: summary,
                detail: recommended.map { "Switch to \($0) for best compatibility." },
                recommendedModel: recommended
            )
        } catch let error as BYOKCoachError {
            return failedResult(
                platform: config.platform,
                start: start,
                detail: error.userFacingMessage(platformName: platformLabel(config.platform))
            )
        } catch {
            return failedResult(
                platform: config.platform,
                start: start,
                detail: "Check your internet connection and API key."
            )
        }
    }

    public static func fetchModels(
        platform: BYOKPlatform,
        apiKey: String,
        transport: any CoachHTTPTransport
    ) async throws -> [BYOKModelDescriptor] {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: \.isNewline) else {
            throw BYOKCoachError.missingKey
        }
        guard
            let url = BYOKHarnessConfig.modelsListURL(for: platform),
            BYOKHarnessConfig.isAllowedHarnessHost(url)
        else {
            throw BYOKCoachError.invalidEndpoint
        }
        let response = try await transport.send(CoachHTTPRequest(
            url: url,
            method: "GET",
            headers: platform.headers(apiKey: key)
        ))
        guard (200 ..< 300).contains(response.statusCode) else {
            throw BYOKCoachError.providerRejected(
                statusCode: response.statusCode,
                message: BYOKCoachError.extractProviderMessage(from: response.body, redacting: key)
            )
        }
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: response.body)
        return parseModels(root: root, platform: platform)
    }

    private static func failedResult(
        platform: BYOKPlatform,
        start: Date,
        detail: String
    ) -> BYOKConnectionCheckResult {
        BYOKConnectionCheckResult(
            isConnected: false,
            latencyMs: Int((Date().timeIntervalSince(start) * 1000).rounded()),
            discoveredModels: curatedCatalog(for: platform),
            summary: "Connection failed",
            detail: detail
        )
    }

    private static func platformLabel(_ platform: BYOKPlatform) -> String {
        switch platform {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        }
    }
}
